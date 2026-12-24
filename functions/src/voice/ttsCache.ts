// TTS cache (Phase 4): Gatto's fixed and repeated lines (openers, goodbyes,
// common recasts) are voiced once and reused. The architecture doc cites a
// 40% TTS cost cut from such a cache. Stored in `ttsCache/{sha1}` (server
// only; the rules deny clients).
import { createHash } from 'node:crypto'
import { FieldValue, type Firestore } from 'firebase-admin/firestore'
import { TTS_MODEL, TTS_VOICE } from './openrouter.js'

/** Firestore documents are at most 1 MiB; keep audio well under it. */
const MAX_CACHED_BYTES = 600_000

export function ttsCacheKey(text: string, model = TTS_MODEL, voice = TTS_VOICE): string {
  return createHash('sha1').update(`${model}\n${voice}\n${text}`).digest('hex')
}

/** The cached mp3 for [text], or null. Never throws. */
export async function readCachedSpeech(db: Pick<Firestore, 'doc'>, text: string): Promise<Uint8Array | null> {
  try {
    const b64 = (await db.doc(`ttsCache/${ttsCacheKey(text)}`).get()).get('mp3')
    return typeof b64 === 'string' && b64 ? new Uint8Array(Buffer.from(b64, 'base64')) : null
  } catch {
    return null
  }
}

/** Stores [audio] for [text] when small enough. Best effort. */
export async function storeCachedSpeech(db: Pick<Firestore, 'doc'>, text: string, audio: Uint8Array): Promise<void> {
  if (audio.length > MAX_CACHED_BYTES) return
  try {
    await db.doc(`ttsCache/${ttsCacheKey(text)}`).set({
      mp3: Buffer.from(audio).toString('base64'),
      text: text.slice(0, 500),
      model: TTS_MODEL,
      voice: TTS_VOICE,
      createdAt: FieldValue.serverTimestamp(),
    })
  } catch {
    // Best effort.
  }
}

export async function cachedSpeak(
  deps: { db: Pick<Firestore, 'doc'>; speak(text: string): Promise<{ audio: Uint8Array; costUsd: number }> },
  text: string,
): Promise<{ audio: Uint8Array; costUsd: number }> {
  const ref = deps.db.doc(`ttsCache/${ttsCacheKey(text)}`)
  try {
    const hit = await ref.get()
    const b64 = hit.get('mp3')
    if (typeof b64 === 'string' && b64) return { audio: new Uint8Array(Buffer.from(b64, 'base64')), costUsd: 0 }
  } catch {
    // Cache trouble never blocks Gatto's voice.
  }
  const fresh = await deps.speak(text)
  if (fresh.audio.length <= MAX_CACHED_BYTES) {
    try {
      await ref.set({
        mp3: Buffer.from(fresh.audio).toString('base64'),
        text: text.slice(0, 500),
        model: TTS_MODEL,
        voice: TTS_VOICE,
        createdAt: FieldValue.serverTimestamp(),
      })
    } catch {
      // Best effort.
    }
  }
  return fresh
}
