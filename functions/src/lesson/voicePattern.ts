// Voices one lesson pattern ("Vorrei un caffè.") for the Say step's speaking
// ladder, the chunk review and the day win. Only text an approved day
// teaches is voiced (never arbitrary client text); the audio goes through
// the TTS cache, so each pattern is generated once for everyone.
import { HttpsError } from 'firebase-functions/v2/https'
import { FieldValue, type Firestore } from 'firebase-admin/firestore'
import type { PatternSource } from '../chat/content.js'
import { costDate } from '../cost/constants.js'
import { costIncrements, costRef } from '../cost/logCost.js'

/** Patterns are short sentences; anything longer is not one. */
export const MAX_PATTERN_CHARS = 200
/** Guards the key against abuse; a day plays a handful of patterns. */
export const DAILY_VOICE_PATTERN_LIMIT = 100

export interface VoicePatternDeps {
  db: Firestore
  patterns: PatternSource
  /** Cached TTS (`cachedSpeak`): a cache hit costs 0. */
  speak(text: string): Promise<{ audio: Uint8Array; costUsd: number }>
  now(): Date
}

export async function voicePattern(
  deps: VoicePatternDeps,
  uid: string | undefined,
  data: unknown,
): Promise<{ audioBase64: string }> {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.')
  const d = (typeof data === 'object' && data !== null ? data : {}) as Record<string, unknown>
  const text = d.text
  if (typeof text !== 'string' || text.trim().length === 0 || text.length > MAX_PATTERN_CHARS) {
    throw new HttpsError('invalid-argument', 'A lesson pattern is required.')
  }

  let approved: boolean
  try {
    approved = await deps.patterns.isApprovedPattern(text)
  } catch (e) {
    console.error('voicePattern: content check failed', e)
    throw new HttpsError('unavailable', 'Audio is not available right now.')
  }
  if (!approved) throw new HttpsError('permission-denied', 'Only lesson patterns can be voiced.')

  const { db } = deps
  const ref = costRef(db, costDate(undefined, deps.now()), uid)
  await db.runTransaction(async (tx) => {
    const used = Number((await tx.get(ref)).get('voicePatternCalls') ?? 0)
    if (used >= DAILY_VOICE_PATTERN_LIMIT) throw new HttpsError('resource-exhausted', 'Try again tomorrow.')
    tx.set(ref, { voicePatternCalls: FieldValue.increment(1) }, { merge: true })
  })

  let voiced
  try {
    voiced = await deps.speak(text)
  } catch (e) {
    console.error('voicePattern: speech failed', e)
    throw new HttpsError('unavailable', 'Audio is not available right now.')
  }
  if (voiced.costUsd > 0) {
    await ref.set(costIncrements({ kind: 'tts_chars', amount: text.length, usd: voiced.costUsd }), { merge: true })
  }
  return { audioBase64: Buffer.from(voiced.audio).toString('base64') }
}
