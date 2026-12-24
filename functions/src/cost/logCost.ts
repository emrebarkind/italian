import { FieldValue, type DocumentReference, type Firestore } from 'firebase-admin/firestore'

export type CostKind = 'voice_minutes' | 'llm_tokens' | 'tts_chars' | 'stt_seconds'

export interface CostEntry {
  kind: CostKind
  amount: number
  usd: number
}

export interface CostContext {
  db: Firestore
  /** Ledger day, `yyyy-mm-dd` (see `costDate`). */
  date: string
  /** Free-mode chat minutes to count against the daily cap. */
  freeChatMinutes?: number
}

export const costRef = (db: Firestore, date: string, uid: string): DocumentReference =>
  db.doc(`costs/${date}/users/${uid}`)

/**
 * The merge-write that adds [entry]: `usd` (total), `amounts.{kind}`,
 * `usdByKind.{kind}` and, when given, `freeChatMinutes`. Use it directly
 * inside a transaction; otherwise call `logCost`.
 */
export function costIncrements(entry: CostEntry, freeChatMinutes?: number): Record<string, unknown> {
  const data: Record<string, unknown> = {
    usd: FieldValue.increment(entry.usd),
    amounts: { [entry.kind]: FieldValue.increment(entry.amount) },
    usdByKind: { [entry.kind]: FieldValue.increment(entry.usd) },
    updatedAt: FieldValue.serverTimestamp(),
  }
  if (freeChatMinutes) data.freeChatMinutes = FieldValue.increment(freeChatMinutes)
  return data
}

/** Atomically adds [entry] to `costs/{date}/users/{uid}`. */
export async function logCost(uid: string, entry: CostEntry, ctx: CostContext): Promise<void> {
  await costRef(ctx.db, ctx.date, uid).set(costIncrements(entry, ctx.freeChatMinutes), { merge: true })
}
