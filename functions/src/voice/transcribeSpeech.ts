import { HttpsError } from 'firebase-functions/v2/https'
import { FieldValue, type Firestore } from 'firebase-admin/firestore'
import { costDate } from '../cost/constants.js'
import { costIncrements, costRef } from '../cost/logCost.js'
import type { AudioFormat } from './openrouter.js'

/** Short answers only (about 20 s of m4a). */
export const MAX_SHORT_AUDIO_BASE64 = 700_000
/** Guards the key against abuse; a day's speaking ladder and review need many (owner: 150). */
export const DAILY_TRANSCRIBE_LIMIT = 150
const FORMATS: readonly AudioFormat[] = ['m4a', 'wav', 'mp3', 'aac', 'webm', 'ogg', 'flac']

export interface TranscribeSpeechDeps {
  db: Firestore
  transcribe(audioBase64: string, format: AudioFormat): Promise<{ text: string; seconds: number; costUsd: number }>
  now(): Date
}

/**
 * Verbatim transcript of one short answer, for speaking exercises outside a
 * chat (e.g. the onboarding scene, before a profile exists). Counted per
 * user and UTC day; the cost is logged like chat speech.
 */
export async function transcribeSpeech(
  deps: TranscribeSpeechDeps,
  uid: string | undefined,
  data: unknown,
): Promise<{ text: string }> {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.')
  const d = (typeof data === 'object' && data !== null ? data : {}) as Record<string, unknown>
  const audio = d.audioBase64
  const format = d.format as AudioFormat
  if (typeof audio !== 'string' || audio.length === 0 || audio.length > MAX_SHORT_AUDIO_BASE64) {
    throw new HttpsError('invalid-argument', 'Audio is missing or too long.')
  }
  if (!FORMATS.includes(format)) throw new HttpsError('invalid-argument', 'Unsupported audio format.')

  const { db } = deps
  const ref = costRef(db, costDate(undefined, deps.now()), uid)
  await db.runTransaction(async (tx) => {
    const used = Number((await tx.get(ref)).get('transcribeCalls') ?? 0)
    if (used >= DAILY_TRANSCRIBE_LIMIT) throw new HttpsError('resource-exhausted', 'Try again tomorrow.')
    tx.set(ref, { transcribeCalls: FieldValue.increment(1) }, { merge: true })
  })

  let heard
  try {
    heard = await deps.transcribe(audio, format)
  } catch (e) {
    console.error('transcribeSpeech failed', e)
    throw new HttpsError('unavailable', 'Listening is not available right now.')
  }
  await ref.set(costIncrements({ kind: 'stt_seconds', amount: heard.seconds, usd: heard.costUsd }), { merge: true })
  return { text: heard.text.trim() }
}
