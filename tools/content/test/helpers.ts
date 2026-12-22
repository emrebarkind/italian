import { fileURLToPath } from 'node:url'
import type { BetaMessage } from '@anthropic-ai/sdk/resources/beta/messages/messages'
import type { ContentStore, ExistingDoc, NarratableDoc, SanityDoc } from '../sanity'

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
    chat: { giuliaRole: 'A friend', userTask: 'Name three things.', targetPhrases: ['Guarda la luce!'] },
    cultureNotes: [{ title: 'San Luigi dei Francesi', body: 'A church near Piazza Navona.' }],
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
    model: 'claude-opus-5-5',
    content: [{ type: 'text', text, citations: null }],
    stop_reason: 'end_turn',
    stop_sequence: null,
    usage: { input_tokens: 1000, output_tokens: 2000 },
    ...opts,
  } as unknown as BetaMessage
}

/** Fake Anthropic client: returns queued messages in order, records params. */
export function fakeAnthropic(queue: BetaMessage[]) {
  const calls: any[] = []
  const client = {
    beta: {
      messages: {
        stream(params: any) {
          calls.push(params)
          const next = queue.shift()
          return {
            finalMessage: async () => {
              if (!next) throw new Error('fake anthropic: no more responses')
              return next
            },
          }
        },
      },
    },
  }
  return { client, calls }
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

  async listNarratable(prefixes: { story: string; wordPrefix: string }): Promise<NarratableDoc[]> {
    return [...this.docs.values()]
      .filter((d) => d._id === prefixes.story || String(d._id).startsWith(prefixes.wordPrefix))
      .map((d) => ({
        _id: d._id,
        _type: d._type,
        _rev: d._rev ?? 'rev1',
        status: d.status,
        body: d.body,
        italian: d.italian,
        article: d.article,
        hasAudio: Boolean(d.audio),
      }))
  }

  async commit(docs: SanityDoc[], deleteIds: string[]) {
    this.commits.push({ docs, deleteIds })
    for (const id of deleteIds) this.docs.delete(id)
    for (const d of docs) this.docs.set(d._id, d)
  }

  async uploadAudio(bytes: Buffer, filename: string) {
    this.uploads.push({ filename, bytes: bytes.length })
    return `file-${this.uploads.length}-mp3`
  }

  async patch(id: string, set: Record<string, unknown>, ifRevisionId?: string) {
    this.patches.push({ id, set, ifRevisionId })
    const d = this.docs.get(id)
    if (d) Object.assign(d, set)
  }
}

export const silent = { log: () => {}, warn: () => {} }
