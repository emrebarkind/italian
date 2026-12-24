import { fileURLToPath } from 'node:url'
import Anthropic from '@anthropic-ai/sdk'
import type { BetaMessage } from '@anthropic-ai/sdk/resources/beta/messages/messages'
import type { ContentStore, ExistingDoc, SanityDoc } from '../sanity'

export const FIXTURE_PLAN = fileURLToPath(new URL('./fixtures/plan.yaml', import.meta.url))

export const DAY2_IDS = ['w_caffe', 'w_cornetto', 'w_acqua', 'w_conto', 'w_vorrei']
export const DAY5_IDS = ['w_quadro', 'w_luce', 'w_uomo', 'w_mano', 'w_guarda']

export const filler = (n: number) => Array.from({ length: n }, () => 'word').join(' ')

const DAY2_MARKED =
  'At the bar Marco says [[w_vorrei|vorrei]] [[w_caffe|un caffè]] and [[w_cornetto|un cornetto]], ' +
  'then [[w_acqua|un po’ d’acqua]] and finally [[w_conto|il conto]].'

export function day2Draft(): any {
  return {
    story: {
      title: 'A morning at the bar',
      body: `${DAY2_MARKED} ${filler(170)}`,
      translationEn: '',
    },
    words: DAY2_IDS.map((id) => ({
      wordId: id,
      italian: id.slice(2),
      article: id === 'w_acqua' ? "l'" : id === 'w_vorrei' ? '' : 'il',
      english: 'x',
      partOfSpeech: id === 'w_vorrei' ? 'verb' : 'noun',
      ipa: '/x/',
      exampleIt: 'Vorrei un caffè.',
      exampleEn: 'I would like a coffee.',
    })),
    game: { title: 'At the bar', storyAfter: '', hotspots: [] },
    chat: {
      giuliaRole: 'Barista at a busy bar in Rome',
      userTask: 'Order an espresso and a cornetto, then ask for the bill.',
      targetPhrases: ['Vorrei un caffè, per favore.', 'Il conto, per favore.'],
    },
    cultureNotes: [{ title: 'Standing at the bar', body: 'Many Romans drink coffee standing at the counter.' }],
    notice: {
      question: 'What comes right after "vorrei" each time in the story?',
      rule: '"Vorrei" means "I would like". Put the thing you want straight after it.',
    },
    patterns: [
      { italian: 'Vorrei un caffè, per favore.', english: "I'd like a coffee, please." },
      { italian: 'Il conto, per favore.', english: 'The bill, please.' },
    ],
  }
}

export function day5Draft(): any {
  const marked =
    '[[w_guarda|Guarda!]] [[w_quadro|Il quadro]] shows [[w_luce|la luce]] on [[w_uomo|l’uomo]] and [[w_mano|la mano]].'
  return {
    story: { title: 'Light in the dark', body: `${marked} ${filler(170)}`, translationEn: '' },
    words: DAY5_IDS.map((id) => ({
      wordId: id,
      italian: id.slice(2),
      article: 'la',
      english: 'x',
      partOfSpeech: 'noun',
      ipa: '/x/',
      exampleIt: 'x',
      exampleEn: 'x',
    })),
    game: {
      title: 'Find it in the painting',
      storyAfter: 'Caravaggio painted it around 1600.',
      hotspots: [
        { box: { x: 0.1, y: 0.2, w: 0.2, h: 0.2 }, correctWordId: 'w_mano', optionWordIds: ['w_luce', 'w_uomo'] },
        { box: { x: 0.5, y: 0.1, w: 0.3, h: 0.3 }, correctWordId: 'w_luce', optionWordIds: ['w_mano', 'w_quadro'] },
      ],
    },
    chat: { giuliaRole: 'A friend', userTask: 'Name three things.', targetPhrases: ['Guarda la luce!', "C'è un uomo."] },
    cultureNotes: [{ title: 'San Luigi dei Francesi', body: 'A church near Piazza Navona.' }],
    notice: { question: 'When does the story say "c\'è" and when "ci sono"?', rule: 'One thing: c\'è. Several: ci sono.' },
    patterns: [
      { italian: 'Guarda la luce!', english: 'Look at the light!' },
      { italian: "C'è un uomo.", english: 'There is a man.' },
    ],
  }
}

export function day2Review(): any {
  return {
    summary: 'Mostly fine.',
    items: [
      { target: 'story', aspect: 'level', verdict: 'ok', quote: '', suggestion: '' },
      { target: 'word:w_caffe', aspect: 'grammar', verdict: 'fix', quote: 'il caffe', suggestion: 'Use caffè with the accent.' },
    ],
  }
}

export function message(text: string, opts: Partial<BetaMessage> = {}): BetaMessage {
  return {
    id: 'msg_1',
    type: 'message',
    role: 'assistant',
    model: 'claude-sonnet-4-6',
    content: [{ type: 'text', text, citations: null }],
    stop_reason: 'end_turn',
    stop_sequence: null,
    usage: { input_tokens: 1000, output_tokens: 2000 },
    ...opts,
  } as unknown as BetaMessage
}

/** A scripted API turn: a full message, a stream that errors after `partialText`, or an HTTP error. */
export type Scripted =
  | BetaMessage
  | { streamError: string; partialText: string; input_tokens: number }
  | { httpStatus: number; body: unknown }

function sse(events: unknown[]): string {
  return events.map((e: any) => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join('')
}

function toSse(m: Exclude<Scripted, { httpStatus: number }>): string {
  const isError = 'streamError' in m
  const text = isError ? m.partialText : m.content.flatMap((b: any) => (b.type === 'text' ? [b.text] : [])).join('')
  const start = {
    type: 'message_start',
    message: {
      id: 'msg_1',
      type: 'message',
      role: 'assistant',
      model: isError ? 'claude-sonnet-4-6' : m.model,
      content: [],
      stop_reason: null,
      stop_sequence: null,
      usage: { input_tokens: isError ? m.input_tokens : m.usage.input_tokens, output_tokens: 0 },
    },
  }
  const block = [
    { type: 'content_block_start', index: 0, content_block: { type: 'text', text: '', citations: null } },
    { type: 'content_block_delta', index: 0, delta: { type: 'text_delta', text } },
  ]
  if (isError) return sse([start, ...block, { type: 'error', error: { type: 'overloaded_error', message: m.streamError } }])
  return sse([
    start,
    ...block,
    { type: 'content_block_stop', index: 0 },
    {
      type: 'message_delta',
      delta: { stop_reason: m.stop_reason, stop_sequence: null, stop_details: (m as any).stop_details ?? null },
      usage: { output_tokens: m.usage.output_tokens },
    },
    { type: 'message_stop' },
  ])
}

/** A fake fetch that streams the queued turns as SSE and records each request. */
export function fakeFetch(queue: Scripted[]) {
  const calls: any[] = []
  const headers: Record<string, string>[] = []
  const urls: string[] = []
  const fetchImpl = async (url: any, init: any) => {
    urls.push(String(url))
    calls.push(JSON.parse(init.body))
    headers.push(Object.fromEntries(new Headers(init.headers).entries()))
    const next = queue.shift()
    if (!next) throw new Error('fake anthropic: no more responses')
    if ('httpStatus' in next) {
      return new Response(JSON.stringify(next.body), {
        status: next.httpStatus,
        headers: { 'content-type': 'application/json' },
      })
    }
    return new Response(toSse(next), { status: 200, headers: { 'content-type': 'text/event-stream' } })
  }
  return { fetchImpl, calls, headers, urls }
}

/**
 * The real Anthropic SDK client over a fake fetch that streams the queued
 * turns as SSE, so the SDK's own streaming and parsing paths run.
 */
export function fakeAnthropic(queue: Scripted[]) {
  const { fetchImpl, calls, headers } = fakeFetch(queue)
  const client = new Anthropic({ apiKey: 'test-key', fetch: fetchImpl as any, maxRetries: 0 })
  return { client, calls, headers }
}

/** In-memory ContentStore. */
export class FakeStore implements ContentStore {
  docs = new Map<string, Record<string, any>>()
  commits: { docs: SanityDoc[]; deleteIds: string[] }[] = []
  uploads: { filename: string; bytes: number }[] = []
  patches: { id: string; set: Record<string, unknown>; ifRevisionId?: string }[] = []
  regions: Record<string, { _id: string; published: boolean }> = { rome: { _id: 'region-rome', published: true } }

  async getDocuments(ids: string[]): Promise<ExistingDoc[]> {
    return ids.flatMap((id) => {
      const d = this.docs.get(id)
      return d ? [{ _id: id, _type: d._type, status: d.status }] : []
    })
  }

  async findRegion(slug: string) {
    return this.regions[slug] ?? null
  }

  async findWordsByWordId(wordIds: string[]) {
    return [...this.docs.values()]
      .filter((d) => d._type === 'word' && wordIds.includes(d.wordId))
      .map((d) => ({ _id: d._id as string, wordId: d.wordId as string }))
  }

  async fetchDocs(ids: string[]) {
    return ids.flatMap((id) => {
      const d = this.docs.get(id)
      return d ? [structuredClone(d)] : []
    })
  }

  created: SanityDoc[] = []

  async createIfAbsent(doc: SanityDoc) {
    if (this.docs.has(doc._id)) throw new Error(`exists: ${doc._id}`)
    this.created.push(doc)
    this.docs.set(doc._id, structuredClone(doc))
  }

  async commit(docs: SanityDoc[], deleteIds: string[]) {
    this.commits.push({ docs, deleteIds })
    for (const id of deleteIds) this.docs.delete(id)
    for (const d of docs) this.docs.set(d._id, structuredClone(d))
  }

  async uploadAudio(bytes: Buffer, filename: string) {
    this.uploads.push({ filename, bytes: bytes.length })
    return `file-${this.uploads.length}-mp3`
  }

  async patch(id: string, set: Record<string, unknown>, ifRevisionId?: string) {
    const d = this.docs.get(id)
    if (!d) throw new Error(`missing: ${id}`)
    if (ifRevisionId && d._rev !== ifRevisionId) throw new Error(`revision mismatch: ${id}`)
    this.patches.push({ id, set, ifRevisionId })
    Object.assign(d, set)
  }
}

export const silent = { log: () => {}, warn: () => {} }
