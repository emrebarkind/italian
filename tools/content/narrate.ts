// npm --prefix tools/content run narrate -- --region rome --day 2 [--yes] [--force]
//
// Narrates the published day's *approved* story and words with Gatto's
// voice (OpenRouter MAI-Voice Luca; NARRATION_PROVIDER=elevenlabs for ElevenLabs). Prints characters and estimated cost first; spends
// nothing without --yes. Uploads the mp3 to Sanity and sets `audio` (the
// app reads `audio.asset->url`) and, for stories, `alignment` on a DRAFT of
// each document: the editor listens in Studio and publishes (spec §5.4).
import { fileURLToPath } from 'node:url'
import { markupToText } from '../../cms/schemaTypes/storyBody'
import { arg, createStore, env, flag, intArg, isMain, RUNS_DIR, type Out } from './cli'
import { appendRunLog, CostMeter, DEFAULT_TTS_USD_PER_1K_CHARS, ttsUsd } from './cost'
import { docIds, draftId, type ContentStore } from './sanity'

export const TTS_MODEL = 'eleven_multilingual_v2'
export const TTS_OUTPUT_FORMAT = 'mp3_44100_128'
/** Multilingual v2 per-request character limit. */
export const TTS_MAX_CHARS = 10000

export interface TtsAlignment {
  characters: string[]
  character_start_times_seconds: number[]
}

export interface Tts {
  withTimestamps(text: string): Promise<{ audio: Buffer; alignment: TtsAlignment }>
}

type Fetch = (url: string, init: { method: string; headers: Record<string, string>; body: string }) => Promise<{
  ok: boolean
  status: number
  json(): Promise<unknown>
  text(): Promise<string>
}>

/** ElevenLabs `POST /v1/text-to-speech/{voice_id}/with-timestamps`. */
export class ElevenLabsTts implements Tts {
  constructor(
    private readonly apiKey: string,
    private readonly voiceId: string,
    private readonly fetchImpl: Fetch = fetch as unknown as Fetch,
  ) {}

  async withTimestamps(text: string) {
    const url = `https://api.elevenlabs.io/v1/text-to-speech/${encodeURIComponent(this.voiceId)}/with-timestamps?output_format=${TTS_OUTPUT_FORMAT}`
    const res = await this.fetchImpl(url, {
      method: 'POST',
      headers: { 'xi-api-key': this.apiKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ text, model_id: TTS_MODEL }),
    })
    if (!res.ok) throw new Error(`ElevenLabs TTS failed: ${res.status} ${await res.text()}`)
    const data = (await res.json()) as { audio_base64?: string; alignment?: TtsAlignment | null }
    if (!data.audio_base64 || !data.alignment) throw new Error('ElevenLabs TTS returned no audio or alignment.')
    return { audio: Buffer.from(data.audio_base64, 'base64'), alignment: data.alignment }
  }
}

export const OPENROUTER_TTS_MODEL = 'microsoft/mai-voice-2.1-flash'
/** Gatto's voice in the app (functions/src/voice/openrouter.ts). */
export const OPENROUTER_TTS_VOICE = 'it-IT-Luca:MAI-Voice-2.1-Flash'
/** MAI-Voice-2.1-Flash price (Whisper timing adds about $0.0004 per minute). */
export const OPENROUTER_TTS_USD_PER_1K_CHARS = 0.015

type OpenRouterFetch = (url: string, init: { method: string; headers: Record<string, string>; body: string }) => Promise<{
  ok: boolean
  status: number
  json(): Promise<unknown>
  text(): Promise<string>
  arrayBuffer(): Promise<ArrayBuffer>
}>

export interface SpokenWord {
  word: string
  start: number
}

const plain = (w: string) =>
  w
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9]/g, '')

/**
 * Character timings for [text] from word timings (Whisper on our own audio):
 * each text word takes the start of the next matching spoken word (looking a
 * few words ahead); a word the recogniser missed keeps the previous time.
 */
export function wordTimesToAlignment(text: string, words: SpokenWord[]): TtsAlignment {
  const characters = [...text]
  const times = new Array<number>(characters.length).fill(0)
  let next = 0
  let last = 0
  const re = /\S+/g
  let m: RegExpExecArray | null
  while ((m = re.exec(text))) {
    const key = plain(m[0])
    let found = -1
    for (let j = next; j < Math.min(words.length, next + 4); j++) {
      if (key && plain(words[j].word) === key) {
        found = j
        break
      }
    }
    if (found >= 0) {
      last = words[found].start
      next = found + 1
    }
    for (let i = m.index; i < m.index + m[0].length; i++) times[i] = last
  }
  // Spaces take the time of the word after them.
  for (let i = characters.length - 2; i >= 0; i--) if (/\s/.test(characters[i])) times[i] = times[i + 1]
  return { characters, character_start_times_seconds: times }
}

/**
 * OpenRouter: MAI-Voice (Luca, Gatto's chat voice) reads the text, then
 * Whisper times its words so the app can highlight along.
 */
export class OpenRouterTts implements Tts {
  constructor(
    private readonly apiKey: string,
    private readonly fetchImpl: OpenRouterFetch = fetch as unknown as OpenRouterFetch,
  ) {}

  private headers() {
    return { Authorization: `Bearer ${this.apiKey}`, 'Content-Type': 'application/json' }
  }

  async withTimestamps(text: string) {
    const speech = await this.fetchImpl('https://openrouter.ai/api/v1/audio/speech', {
      method: 'POST',
      headers: this.headers(),
      body: JSON.stringify({ model: OPENROUTER_TTS_MODEL, voice: OPENROUTER_TTS_VOICE, input: text, response_format: 'mp3' }),
    })
    if (!speech.ok) throw new Error(`OpenRouter TTS failed: ${speech.status} ${await speech.text()}`)
    const audio = Buffer.from(await speech.arrayBuffer())
    const stt = await this.fetchImpl('https://openrouter.ai/api/v1/audio/transcriptions', {
      method: 'POST',
      headers: this.headers(),
      body: JSON.stringify({
        model: 'openai/whisper-large-v3',
        input_audio: { data: audio.toString('base64'), format: 'mp3' },
        response_format: 'verbose_json',
        timestamp_granularities: ['word'],
        language: 'it',
      }),
    })
    if (!stt.ok) throw new Error(`OpenRouter word timing failed: ${stt.status} ${await stt.text()}`)
    const data = (await stt.json()) as { words?: { word?: unknown; start?: unknown }[] }
    const words = (data.words ?? []).flatMap((w) =>
      typeof w.word === 'string' && typeof w.start === 'number' ? [{ word: w.word, start: w.start }] : [],
    )
    return { audio, alignment: wordTimesToAlignment(text, words) }
  }
}

export interface AlignmentPoint {
  charStart: number
  startSec: number
}

/**
 * Maps TTS character timings onto offsets in `text` (the story's surface
 * text, as the app computes it) and keeps one point per word start.
 * Characters the TTS dropped or changed are skipped.
 */
export function alignmentPoints(text: string, a: TtsAlignment): AlignmentPoint[] {
  const times = new Map<number, number>()
  let pos = 0
  a.characters.forEach((ch, i) => {
    const found = text.indexOf(ch, pos)
    if (found === -1 || found - pos > 3) return // not in the text nearby: skip
    times.set(found, a.character_start_times_seconds[i])
    pos = found + ch.length
  })
  const points: AlignmentPoint[] = []
  for (const [offset, t] of [...times.entries()].sort((x, y) => x[0] - y[0])) {
    const startsWord = !/\s/.test(text[offset]) && (offset === 0 || /\s/.test(text[offset - 1]))
    if (startsWord) points.push({ charStart: offset, startSec: Math.round(t * 1000) / 1000 })
  }
  return points
}

/** What a word card says aloud: article + word (`l'acqua`, `il caffè`). */
export function wordSpeech(article: string | undefined, italian: string): string {
  if (!article) return italian
  return /['’]$/.test(article) ? `${article}${italian}` : `${article} ${italian}`
}

/** What is read aloud for a story or word document. */
export function narrationText(doc: Record<string, any>): string {
  return doc._type === 'story' ? markupToText(doc.body ?? '') : wordSpeech(doc.article, doc.italian ?? '')
}

interface Job {
  id: string
  published: Record<string, any>
  draft?: Record<string, any>
  text: string
}

export interface NarrateDeps {
  store: ContentStore
  /** Built only when audio is actually generated (a dry run needs no keys). */
  tts: () => Tts
  meter: CostMeter
  out: Out
}

export interface NarrateOpts {
  region: string
  dayNumber: number
  yes: boolean
  force: boolean
  usdPer1kChars: number
}

/** The only fields narration may write, and only onto a draft. */
export const NARRATION_FIELDS = ['audio', 'alignment'] as const

/**
 * Puts narration onto `drafts.<id>` so the editor listens before it reaches
 * the app: patches an existing draft (at its revision) or creates the draft
 * as a copy of the published document plus the narration fields. Status and
 * every other field stay as published.
 */
export async function writeNarrationDraft(store: ContentStore, job: Job, set: Record<string, unknown>): Promise<boolean> {
  for (const k of Object.keys(set)) {
    if (!(NARRATION_FIELDS as readonly string[]).includes(k)) throw new Error(`Narration may only write ${NARRATION_FIELDS.join('/')}, not ${k}.`)
  }
  if (job.draft) {
    await store.patch(job.draft._id, set, job.draft._rev)
    return true
  }
  const [now] = await store.fetchDocs([job.id])
  if (!now || now._rev !== job.published._rev) return false // changed meanwhile
  const { _rev, _createdAt, _updatedAt, ...rest } = job.published
  await store.createIfAbsent({ ...rest, _id: draftId(job.id), _type: rest._type, status: rest.status, ...set })
  return true
}

export async function narrateDay(deps: NarrateDeps, opts: NarrateOpts): Promise<void> {
  const ids = docIds(opts.region, opts.dayNumber)
  const [day] = await deps.store.fetchDocs([ids.day])
  if (!day) throw new Error(`${ids.day} is not published. Publish the day (with its story and words) first.`)
  const refIds: string[] = [day.story?._ref, ...((day.words ?? []) as { _ref?: string }[]).map((w) => w._ref)].filter(
    (r): r is string => typeof r === 'string',
  )
  const docs = await deps.store.fetchDocs([...refIds, ...refIds.map(draftId)])
  const byId = new Map(docs.map((d) => [d._id as string, d]))

  const jobs: Job[] = []
  for (const id of new Set(refIds)) {
    const published = byId.get(id)
    const draft = byId.get(draftId(id))
    if (!published) {
      deps.out.log(`skip ${id}: not published`)
      continue
    }
    if (published.status !== 'approved') {
      deps.out.log(`skip ${id}: not approved (status ${published.status ?? 'none'})`)
      continue
    }
    const text = narrationText(published)
    if (draft && narrationText(draft) !== text) {
      deps.out.warn(`skip ${id}: its draft has unpublished text edits. Publish or discard the draft, then narrate.`)
      continue
    }
    if (!opts.force && draft?.audio?.asset) {
      deps.out.log(`skip ${id}: narrated, waiting for the editor to listen and publish (use --force to redo)`)
      continue
    }
    if (!opts.force && !draft && published.audio?.asset) {
      deps.out.log(`skip ${id}: already narrated (use --force to redo)`)
      continue
    }
    if (!text.trim()) {
      deps.out.warn(`skip ${id}: nothing to read`)
      continue
    }
    if (text.length > TTS_MAX_CHARS) throw new Error(`${id} is ${text.length} characters; the TTS limit is ${TTS_MAX_CHARS}.`)
    jobs.push({ id, published, draft, text })
  }

  const chars = jobs.reduce((s, j) => s + j.text.length, 0)
  deps.out.log(
    `${jobs.length} document(s) to narrate, ${chars} characters ` +
      `(≈ $${ttsUsd(chars, opts.usdPer1kChars).toFixed(2)} at $${opts.usdPer1kChars}/1K chars).`,
  )
  if (!jobs.length) return
  if (!opts.yes) {
    deps.out.log('Nothing was sent. Re-run with --yes to narrate and spend the credits.')
    return
  }

  const tts = deps.tts()
  for (const job of jobs) {
    const { audio, alignment } = await tts.withTimestamps(job.text)
    deps.meter.addTts(job.id, job.text.length, opts.usdPer1kChars)
    const assetId = await deps.store.uploadAudio(audio, `${job.id}.mp3`)
    const set: Record<string, unknown> = { audio: { _type: 'file', asset: { _type: 'reference', _ref: assetId } } }
    if (job.published._type === 'story') {
      set.alignment = alignmentPoints(job.text, alignment).map((p, i) => ({
        _key: `a${i}`,
        _type: 'alignmentPoint',
        ...p,
      }))
    }
    if (await writeNarrationDraft(deps.store, job, set)) {
      deps.out.log(`narrated ${job.id} → drafts.${job.id} (listen in Studio, then publish)`)
    } else {
      deps.out.warn(`${job.id} changed while narrating; audio not attached. Run narrate again.`)
    }
  }
  deps.out.log('Audio is on drafts only. Listen to each in Sanity Studio and publish to release it to the app.')
}

async function main() {
  const region = arg('region')
  const dayNumber = intArg('day')
  const yes = flag('yes')
  const force = flag('force')
  const rawRate = process.env.TTS_USD_PER_1K_CHARS?.trim()
  const rate = rawRate
    ? Number(rawRate)
    : process.env.NARRATION_PROVIDER?.trim() === 'elevenlabs'
      ? DEFAULT_TTS_USD_PER_1K_CHARS
      : OPENROUTER_TTS_USD_PER_1K_CHARS
  const meter = new CostMeter()
  const out: Out = { log: (s) => console.log(s), warn: (s) => console.warn(s) }
  let error: string | undefined
  try {
    if (!Number.isFinite(rate) || rate < 0) throw new Error(`TTS_USD_PER_1K_CHARS must be a number ≥ 0, got "${rawRate}".`)
    // OpenRouter (Luca) by default; NARRATION_PROVIDER=elevenlabs for the old voice.
    const tts =
      process.env.NARRATION_PROVIDER?.trim() === 'elevenlabs'
        ? () => new ElevenLabsTts(env('ELEVENLABS_API_KEY'), env('GIULIA_VOICE_ID'))
        : () => new OpenRouterTts(env('OPENROUTER_API_KEY'))
    await narrateDay({ store: createStore(), tts, meter, out }, { region, dayNumber, yes, force, usdPer1kChars: rate })
  } catch (e) {
    error = (e as Error).message
    console.error(`\n${error}`)
    process.exitCode = 1
  } finally {
    const file = await appendRunLog(RUNS_DIR, { command: 'narrate', args: { region, day: dayNumber, yes, force }, error }, meter)
    console.log(`${meter.summary()} (logged to ${file})`)
  }
}

if (isMain(fileURLToPath(import.meta.url))) await main()
