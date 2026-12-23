import { timingSafeEqual } from 'node:crypto'
import { FieldValue, Timestamp, type Firestore } from 'firebase-admin/firestore'

const supported = new Set([
  'INITIAL_PURCHASE', 'RENEWAL', 'NON_RENEWING_PURCHASE', 'PRODUCT_CHANGE',
  'CANCELLATION', 'EXPIRATION', 'BILLING_ISSUE',
])
const day = 86_400_000

function validId(value: unknown): value is string {
  return typeof value === 'string' && /^[a-zA-Z0-9_:-]{1,128}$/.test(value)
}

function validTime(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value > 0 && value < 253370000000000
}

function passExpiry(date: unknown, purchased: number): Timestamp {
  if (typeof date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(date)) {
    const trip = Date.parse(date)
    if (trip >= purchased - 2 * day && trip <= purchased + 367 * day && new Date(trip).toISOString().startsWith(date)) {
      return Timestamp.fromMillis(trip + 30 * day)
    }
  }
  return Timestamp.fromMillis(purchased + 60 * day)
}

export async function handleRevenueCatEvent(
  { db, secret }: { db: Firestore; secret: string },
  req: { authorization?: string; event: unknown },
): Promise<number> {
  const expected = Buffer.from(`Bearer ${secret}`)
  const received = Buffer.from(req.authorization ?? '')
  if (!secret || received.length !== expected.length || !timingSafeEqual(received, expected)) return 401
  if (!req.event || typeof req.event !== 'object') return 400
  const event = req.event as Record<string, unknown>
  const { type, id, app_user_id: uid, product_id: product, event_timestamp_ms: at } = event
  if (typeof type !== 'string') return 400
  if (!supported.has(type) || (product !== 'gatto_trip_pass' && product !== 'gatto_annual')) return 200
  if (!validId(uid) || !validId(id)) return 400
  const pass = product === 'gatto_trip_pass'
  const field = pass ? 'tripPassUntil' : 'premiumUntil'
  const clock = pass ? 'tripPassEventMs' : 'premiumEventMs'
  const ref = db.doc(`entitlements/${uid}`)
  const marker = ref.collection('events').doc(id)
  await db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return
    const current = await tx.get(ref)
    if (validTime(at) && current.get(clock) > at) return
    let until: Timestamp | null = current.get(field) ?? null
    if (type === 'EXPIRATION' || (pass && type === 'CANCELLATION' && event.cancel_reason === 'CUSTOMER_SUPPORT')) {
      until = null
    } else if (pass) {
      if (type === 'INITIAL_PURCHASE' || type === 'NON_RENEWING_PURCHASE') {
        if (!validTime(event.purchased_at_ms)) return
        const profile = await tx.get(db.doc(`users/${uid}`))
        const draft = event.subscriber_attributes as { trip_date?: { value?: string } } | undefined
        until = passExpiry(profile.exists ? profile.get('tripDate') : draft?.trip_date?.value, event.purchased_at_ms)
      }
    } else if (validTime(event.expiration_at_ms)) {
      until = Timestamp.fromMillis(event.expiration_at_ms)
    } else if (type !== 'BILLING_ISSUE' && type !== 'CANCELLATION') {
      return
    }
    tx.set(ref, {
      premiumUntil: current.get('premiumUntil') ?? null,
      tripPassUntil: current.get('tripPassUntil') ?? null,
      [field]: until,
      ...(validTime(at) ? { [clock]: at } : {}),
      source: 'revenuecat', updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true })
    tx.create(marker, { type, processedAt: FieldValue.serverTimestamp() })
  })
  return 200
}
