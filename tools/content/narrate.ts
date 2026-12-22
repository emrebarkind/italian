// npm --prefix tools/content run narrate -- --region rome --day 2 [--yes] [--force]
//
// Narrates the day's *approved* (published) story and words with Giulia's
// ElevenLabs voice. Prints characters and estimated cost first; spends
// nothing without --yes. Uploads the mp3 to Sanity and sets `audio` (the
// app reads `audio.asset->url`) and, for stories, `alignment`.
import { fileURLToPath } from 'node:url'
import { markupToText } from '../../cms/schemaTypes/storyBody'
import { arg, createStore, env, flag, intArg, isMain, RUNS_DIR, type Out } from './cli'
import { appendRunLog, CostMeter, DEFAULT_TTS_USD_PER_1K_CHARS, ttsUsd } from './cost'
import { docIds, type ContentStore, type NarratableDoc } from './sanity'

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

interface Job {
  doc: NarratableDoc
  text: string
}

export interface NarrateDeps {
  store: ContentStore
  tts: Tts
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

export async function narrateDay(deps: NarrateDeps, opts: NarrateOpts): Promise<void> {
  const ids = docIds(opts.region, opts.dayNumber)
  const docs = await deps.store.listNarratable({ story: ids.story, wordPrefix: ids.wordPrefix })
  const jobs: Job[] = []
  for (const doc of docs.sort((a, b) => a._id.localeCompare(b._id))) {
    if (doc._id.startsWith('drafts.')) continue
    if (doc.status !== 'approved') {
      deps.out.log(`skip ${doc._id}: not approved (status ${doc.status ?? 'none'})`)
      continue
    }
    if (doc.hasAudio && !opts.force) {
      deps.out.log(`skip ${doc._id}: already narrated (use --force to redo)`)
      continue
    }
    const text = doc._type === 'story' ? markupToText(doc.body ?? '') : wordSpeech(doc.article, doc.italian ?? '')
    if (!text.trim()) {
      deps.out.warn(`skip ${doc._id}: nothing to read`)
      continue
    }
    if (text.length > TTS_MAX_CHARS) throw new Error(`${doc._id} is ${text.length} characters; the TTS limit is ${TTS_MAX_CHARS}.`)
    jobs.push({ doc, text })
  }
  // Story first, then words.
  jobs.sort((a, b) => Number(a.doc._type !== 'story') - Number(b.doc._type !== 'story'))

  const chars = jobs.reduce((s, j) => s + j.text.length, 0)
  deps.out.log(
    `${jobs.length} document(s) to narrate, ${chars} characters ` +
      `(≈ ${chars} ElevenLabs credits on ${TTS_MODEL}, ≈ $${ttsUsd(chars, opts.usdPer1kChars).toFixed(2)} at $${opts.usdPer1kChars}/1K chars).`,
  )
  if (!jobs.length) return
  const pendingDrafts = await deps.store.getDocuments(jobs.map((j) => `drafts.${j.doc._id}`))
  for (const d of pendingDrafts) {
    deps.out.warn(
      `warning: ${d._id} has unpublished edits. Audio goes on the published version; publish or discard the draft first, then narrate, or the next publish will drop the audio.`,
    )
  }
  if (!opts.yes) {
    deps.out.log('Nothing was sent. Re-run with --yes to narrate and spend the credits.')
    return
  }

  for (const job of jobs) {
    const { audio, alignment } = await deps.tts.withTimestamps(job.text)
    deps.meter.addTts(job.doc._id, job.text.length, opts.usdPer1kChars)
    const assetId = await deps.store.uploadAudio(audio, `${job.doc._id}.mp3`)
    const set: Record<string, unknown> = { audio: { _type: 'file', asset: { _type: 'reference', _ref: assetId } } }
    if (job.doc._type === 'story') {
      set.alignment = alignmentPoints(job.text, alignment).map((p, i) => ({
        _key: `a${i}`,
        _type: 'alignmentPoint',
        ...p,
      }))
    }
    await deps.store.patch(job.doc._id, set, job.doc._rev)
    deps.out.log(`narrated ${job.doc._id}`)
  }
}

async function main() {
  const region = arg('region')
  const dayNumber = intArg('day')
  const yes = flag('yes')
  const force = flag('force')
  const rate = Number(process.env.TTS_USD_PER_1K_CHARS || DEFAULT_TTS_USD_PER_1K_CHARS)
  const meter = new CostMeter()
  const out: Out = { log: (s) => console.log(s), warn: (s) => console.warn(s) }
  let error: string | undefined
  try {
    const tts = new ElevenLabsTts(env('ELEVENLABS_API_KEY'), env('GIULIA_VOICE_ID'))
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
