// Streams one of Gatto's lines as mp3 (latency: the app shows the reply text
// at once and starts playing as soon as the first audio bytes arrive).
// GET ?sessionId=…&turn=N with the learner's Firebase ID token. Lines are
// cached (ttsCache), so a repeated line costs nothing and comes back whole.
import type { Firestore } from 'firebase-admin/firestore'
import { costDate } from '../cost/constants.js'
import { logCost } from '../cost/logCost.js'
import { readCachedSpeech, storeCachedSpeech } from './ttsCache.js'

export interface SpeakTurnDeps {
  db: Firestore
  /** The uid for a valid Firebase ID token, else null. */
  verifyIdToken(token: string): Promise<string | null>
  /** Streamed TTS for the text (mp3 chunks). */
  stream(text: string): Promise<AsyncIterable<Uint8Array>>
  usdPerChar: number
  now(): Date
}

export interface SpeakRequest {
  method: string
  authorization: string | undefined
  query: Record<string, unknown>
}

/** The slice of an HTTP response this handler writes. */
export interface SpeakResponse {
  setHeader(name: string, value: string): void
  writeHead(status: number): void
  write(chunk: Uint8Array): boolean
  end(chunk?: Uint8Array | string): void
}

const SESSION_ID = /^[A-Za-z0-9_-]{1,128}$/

function fail(res: SpeakResponse, status: number) {
  res.writeHead(status)
  res.end()
}

export async function speakTurn(deps: SpeakTurnDeps, req: SpeakRequest, res: SpeakResponse): Promise<void> {
  if (req.method !== 'GET') return fail(res, 405)
  const sessionId = String(req.query.sessionId ?? '')
  const turn = Number(req.query.turn)
  if (!SESSION_ID.test(sessionId) || !Number.isInteger(turn) || turn < 0) return fail(res, 400)
  const token = /^Bearer (.+)$/.exec(req.authorization ?? '')?.[1]
  const uid = token ? await deps.verifyIdToken(token).catch(() => null) : null
  if (!uid) return fail(res, 401)

  const snap = await deps.db.doc(`users/${uid}/chatSessions/${sessionId}`).get()
  const line = (snap.get('turns') as { role?: string; text?: string }[] | undefined)?.[turn]
  if (!snap.exists || line?.role !== 'gatto' || typeof line.text !== 'string' || !line.text.trim()) return fail(res, 404)
  const text = line.text.trim()

  // The cache check and the TTS request start together; a hit just drops the stream.
  const streaming = deps.stream(text)
  streaming.catch(() => {})
  const cached = await readCachedSpeech(deps.db, text)
  if (cached) {
    res.setHeader('content-type', 'audio/mpeg')
    res.setHeader('cache-control', 'private, max-age=3600')
    res.writeHead(200)
    res.end(cached)
    return
  }

  let audio: AsyncIterable<Uint8Array>
  try {
    audio = await streaming
  } catch (e) {
    console.error('speakTurn TTS failed', sessionId, e)
    return fail(res, 502)
  }
  res.setHeader('content-type', 'audio/mpeg')
  res.setHeader('cache-control', 'private, max-age=3600')
  res.writeHead(200)
  const parts: Uint8Array[] = []
  for await (const chunk of audio) {
    parts.push(chunk)
    res.write(chunk)
  }
  res.end()
  const all = new Uint8Array(Buffer.concat(parts))
  await storeCachedSpeech(deps.db, text, all)
  const profile = await deps.db.doc(`users/${uid}`).get()
  await logCost(
    uid,
    { kind: 'tts_chars', amount: text.length, usd: text.length * deps.usdPerChar },
    { db: deps.db, date: costDate(profile.get('timezone') as string | undefined, deps.now()) },
  ).catch(() => {})
}
