import { FieldValue, type Firestore } from 'firebase-admin/firestore'

export type CostKind = 'voice_minutes' | 'llm_tokens' | 'tts_chars'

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

/**
 * Atomically adds [entry] to `costs/{date}/users/{uid}`:
 * `usd` (total), `amounts.{kind}`, `usdByKind.{kind}` and, when given,
 * `freeChatMinutes`.
 */
export async function logCost(uid: string, entry: CostEntry, ctx: CostContext): Promise<void> {
  const data: Record<string, unknown> = {
    usd: FieldValue.increment(entry.usd),
    amounts: { [entry.kind]: FieldValue.increment(entry.amount) },
    usdByKind: { [entry.kind]: FieldValue.increment(entry.usd) },
    updatedAt: FieldValue.serverTimestamp(),
  }
  if (ctx.freeChatMinutes) data.freeChatMinutes = FieldValue.increment(ctx.freeChatMinutes)
  await ctx.db.doc(`costs/${ctx.date}/users/${uid}`).set(data, { merge: true })
}
