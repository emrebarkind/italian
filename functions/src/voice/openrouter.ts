// OpenRouter speech calls for push-to-talk chat. Verified against the
// OpenRouter docs and live model list (2026-12-24):
// POST /api/v1/audio/transcriptions with JSON `{model, input_audio:{data, format}}`
// returns `{text, usage:{seconds, cost}}`; POST /api/v1/audio/speech returns raw
// audio bytes (non-200 returns a JSON error). The key stays server-side.

const BASE = 'https://openrouter.ai/api/v1'

/** Whisper keeps the learner's own words; the evaluator needs their real errors. */
export const STT_MODEL = 'openai/whisper-large-v3'
/** Second, independent ASR: disagreement with Whisper flags unreliable transcripts (E5). */
export const ALT_STT_MODEL = 'openai/gpt-4o-mini-transcribe'
/** Low-latency, 23 languages including Italian and English. */
export const TTS_MODEL = 'microsoft/mai-voice-2.1-flash'
/** Italian male voice for Gatto; it also reads English lines. */
export const TTS_VOICE = 'it-IT-Luca:MAI-Voice-2.1-Flash'
/** Price of TTS_MODEL per input character (OpenRouter models API). */
export const TTS_USD_PER_CHAR = 0.000015

const VERBATIM_PROMPT =
  'A learner of Italian is speaking, mixing Italian and English. Write the words exactly as spoken, ' +
  'keeping every grammar mistake, wrong ending and hesitation. Do not correct anything.'

export type AudioFormat = 'm4a' | 'wav' | 'mp3' | 'aac' | 'webm' | 'ogg' | 'flac'

type Fetch = (
  url: string,
  init: { method: string; headers: Record<string, string>; body: string },
) => Promise<{ ok: boolean; status: number; json(): Promise<unknown>; arrayBuffer(): Promise<ArrayBuffer> }>

const headers = (apiKey: string) => ({ Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' })

export async function transcribe(
  input: { audioBase64: string; format: AudioFormat; apiKey: string; model?: string },
  fetchImpl: Fetch = fetch,
): Promise<{ text: string; seconds: number; costUsd: number }> {
  const res = await fetchImpl(`${BASE}/audio/transcriptions`, {
    method: 'POST',
    headers: headers(input.apiKey),
    body: JSON.stringify({
      model: input.model ?? STT_MODEL,
      input_audio: { data: input.audioBase64, format: input.format },
      prompt: VERBATIM_PROMPT,
      temperature: 0,
      response_format: 'json',
    }),
  })
  if (!res.ok) throw new Error(`OpenRouter transcription failed: ${res.status}`)
  const body = (await res.json()) as { text?: unknown; usage?: { seconds?: unknown; cost?: unknown } }
  if (typeof body.text !== 'string') throw new Error('OpenRouter transcription text missing')
  return {
    text: body.text.trim(),
    seconds: typeof body.usage?.seconds === 'number' ? body.usage.seconds : 0,
    costUsd: typeof body.usage?.cost === 'number' ? body.usage.cost : 0,
  }
}

export async function speak(
  input: { text: string; apiKey: string },
  fetchImpl: Fetch = fetch,
): Promise<{ audio: Uint8Array; costUsd: number }> {
  const text = input.text.trim()
  if (text.length === 0) throw new Error('Cannot speak empty text')
  const res = await fetchImpl(`${BASE}/audio/speech`, {
    method: 'POST',
    headers: headers(input.apiKey),
    body: JSON.stringify({ model: TTS_MODEL, input: text, voice: TTS_VOICE, response_format: 'mp3' }),
  })
  if (!res.ok) throw new Error(`OpenRouter speech failed: ${res.status}`)
  return { audio: new Uint8Array(await res.arrayBuffer()), costUsd: text.length * TTS_USD_PER_CHAR }
}

/** Streamed TTS: mp3 chunks as OpenRouter produces them (first bytes in about 0.5 s). */
export async function speakStream(
  input: { text: string; apiKey: string },
  fetchImpl: typeof fetch = fetch,
): Promise<AsyncIterable<Uint8Array>> {
  const text = input.text.trim()
  if (text.length === 0) throw new Error('Cannot speak empty text')
  const res = await fetchImpl(`${BASE}/audio/speech`, {
    method: 'POST',
    headers: headers(input.apiKey),
    body: JSON.stringify({ model: TTS_MODEL, input: text, voice: TTS_VOICE, response_format: 'mp3' }),
  })
  if (!res.ok || !res.body) throw new Error(`OpenRouter speech failed: ${res.status}`)
  const reader = res.body.getReader()
  return {
    async *[Symbol.asyncIterator]() {
      for (;;) {
        const { done, value } = await reader.read()
        if (done) return
        if (value) yield value
      }
    },
  }
}
