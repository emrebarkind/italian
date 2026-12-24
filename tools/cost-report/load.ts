import { getApps, initializeApp } from 'firebase-admin/app'
import { getFirestore, Timestamp, type Firestore } from 'firebase-admin/firestore'
import { dateRange, type CostRecord, type DayDoc, type UserProgress } from './compute'

export interface Connection {
  project?: string
  emulator?: boolean
}

export function connect(c: Connection): Firestore {
  if (c.emulator) {
    process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080'
    c.project ??= 'demo-viaggio'
  }
  const app = getApps()[0] ?? initializeApp(c.project ? { projectId: c.project } : undefined)
  return getFirestore(app)
}

const num = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) ? v : 0)

/** `costs/{date}/users/{uid}` for every date in range. */
export async function loadCosts(db: Firestore, from: string, to: string): Promise<CostRecord[]> {
  const days = await Promise.all(
    dateRange(from, to).map(async (date) => {
      const snap = await db.collection(`costs/${date}/users`).get()
      return snap.docs.map((d): CostRecord => {
        const x = d.data()
        const k = (x.usdByKind ?? {}) as Record<string, unknown>
        return {
          date,
          uid: d.id,
          usd: num(x.usd),
          usdByKind: {
            voice_minutes: num(k.voice_minutes),
            llm_tokens: num(k.llm_tokens),
            tts_chars: num(k.tts_chars),
          },
        }
      })
    }),
  )
  return days.flat()
}

/**
 * Every user profile plus all their day documents. Reads everything and
 * filters in memory: fine at MVP scale and avoids needing a collection-group
 * index on `startedAt`.
 */
export async function loadProgress(db: Firestore): Promise<UserProgress[]> {
  const [users, days] = await Promise.all([
    db.collection('users').get(),
    db.collectionGroup('days').get(),
  ])
  const byUid = new Map<string, UserProgress>()
  for (const u of users.docs) {
    const x = u.data()
    byUid.set(u.id, {
      uid: u.id,
      measuredLevel: typeof x.measuredLevel === 'string' ? x.measuredLevel : undefined,
      placementLevel: typeof x.placementLevel === 'string' ? x.placementLevel : undefined,
      timezone: typeof x.timezone === 'string' ? x.timezone : undefined,
      days: {},
    })
  }
  for (const d of days.docs) {
    // Path: users/{uid}/days/{dayId}; ignore any other `days` collection.
    const parent = d.ref.parent.parent
    if (!parent || parent.parent.id !== 'users') continue
    const user = byUid.get(parent.id)
    if (!user) continue
    const x = d.data()
    const doc: DayDoc = {
      startedAtMs: x.startedAt instanceof Timestamp ? x.startedAt.toMillis() : undefined,
      completedAtLocal: typeof x.completedAtLocal === 'string' ? x.completedAtLocal : undefined,
    }
    user.days[d.id] = doc
  }
  return [...byUid.values()]
}
