import { timingSafeEqual } from 'node:crypto'
import { FieldValue, Timestamp, type Firestore } from 'firebase-admin/firestore'

const supported = new Set([
  'INITIAL_PURCHASE', 'RENEWAL', 'NON_RENEWING_PURCHASE', 'PRODUCT_CHANGE',
  'CANCELLATION', 'EXPIRATION', 'BILLING_ISSUE',
])

function validId(value: unknown): value is string {
  return typeof value === 'string' && /^[a-zA-Z0-9_:-]{1,128}$/.test(value)
}

function validTime(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value > 0 && value < 253370000000000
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
  // Only the annual subscription grants access (Trip Pass was dropped).
  if (!supported.has(type) || product !== 'gatto_annual') return 200
  if (!validId(uid) || !validId(id)) return 400
  const ref = db.doc(`entitlements/${uid}`)
  const marker = ref.collection('events').doc(id)
  await db.runTransaction(async (tx) => {
    if ((await tx.get(marker)).exists) return
    const current = await tx.get(ref)
    if (validTime(at) && current.get('premiumEventMs') > at) return
    let until: Timestamp | null = current.get('premiumUntil') ?? null
    if (type === 'EXPIRATION') {
      until = null
    } else if (validTime(event.expiration_at_ms)) {
      until = Timestamp.fromMillis(event.expiration_at_ms)
    } else if (type !== 'BILLING_ISSUE' && type !== 'CANCELLATION') {
      return
    }
    tx.set(ref, {
      premiumUntil: until,
      ...(validTime(at) ? { premiumEventMs: at } : {}),
      source: 'revenuecat', updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true })
    tx.create(marker, { type, processedAt: FieldValue.serverTimestamp() })
  })
  return 200
}
