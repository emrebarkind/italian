// Sanity documents for a drafted day, the write guards, and the store
// (a thin @sanity/client wrapper; tests use an in-memory fake).
import type { SanityClient } from '@sanity/client'
import { wordIdsOf, type Plan, type PlanDay } from './plan'
import { formatReport, type Review } from './review'
import { MAX_CULTURE_NOTES, type Draft } from './schema'

export const SANITY_API_VERSION = '2025-02-19'
export const DRAFT_STATUS = 'in_review'

export interface SanityDoc {
  _id: string
  _type: string
  status: string
  [field: string]: any
}

export interface ExistingDoc {
  _id: string
  _type: string
  status?: string
}


/** Everything the scripts read from or write to Sanity. */
export interface ContentStore {
  /** Existing documents among exactly `ids` (pass draft ids explicitly). */
  getDocuments(ids: string[]): Promise<ExistingDoc[]>
  /** Full documents among exactly `ids`. */
  fetchDocs(ids: string[]): Promise<Record<string, any>[]>
  /** The region document by slug; `published` is false when only a draft exists. */
  findRegion(slug: string): Promise<{ _id: string; published: boolean } | null>
  /** Word documents (published or draft) that use any of `wordIds`. */
  findWordsByWordId(wordIds: string[]): Promise<{ _id: string; wordId: string }[]>
  /** One transaction: createOrReplace `docs`, delete `deleteIds`. */
  commit(docs: SanityDoc[], deleteIds: string[]): Promise<void>
  /** Uploads an mp3 file asset and returns its asset id. */
  uploadAudio(bytes: Buffer, filename: string): Promise<string>
  /** Creates a document; fails if one with that id already exists. */
  createIfAbsent(doc: SanityDoc): Promise<void>
  /** Sets fields on one document, only if it is still at `ifRevisionId`. */
  patch(id: string, set: Record<string, unknown>, ifRevisionId?: string): Promise<void>
}

/** Deterministic published ids for a day; drafts are `drafts.<id>`. */
export function docIds(region: string, day: number) {
  const base = `${region}-${day}`
  return {
    day: `day-${base}`,
    story: `story-${base}`,
    game: `game-${base}`,
    chat: `chat-${base}`,
    word: (wordId: string) => `word-${base}-${wordId.replace(/^w_/, '').replace(/_/g, '-')}`,
    wordPrefix: `word-${base}-`,
    culture: (n: number) => `culture-${base}-${n}`,
  }
}

export const draftId = (id: string) => `drafts.${id}`
const publishedId = (id: string) => id.replace(/^drafts\./, '')

/** Every published id `generate` may write a draft of (culture notes: all slots). */
export function targetIds(plan: Plan, day: PlanDay): string[] {
  const ids = docIds(plan.region, day.number)
  return [
    ids.day,
    ids.story,
    ids.game,
    ids.chat,
    ...wordIdsOf(day).map(ids.word),
    ...Array.from({ length: MAX_CULTURE_NOTES }, (_, i) => ids.culture(i + 1)),
  ]
}

export class ApprovedConflictError extends Error {
  constructor(readonly ids: string[]) {
    super(
      `Refusing to write: these documents are already approved and published: ${ids.join(', ')}.\n` +
        'The script never overwrites approved content. To regenerate, change their status in Sanity Studio ' +
        '(e.g. back to "In review") and publish, or edit them by hand.',
    )
    this.name = 'ApprovedConflictError'
  }
}

/**
 * Throws when any published version of `ids` is approved. Returns the
 * existing published and draft documents for `ids`.
 */
export async function assertWritable(
  store: ContentStore,
  ids: string[],
  opts: { reviseApproved?: boolean } = {},
): Promise<ExistingDoc[]> {
  const existing = await store.getDocuments([...ids, ...ids.map(draftId)])
  const approved = existing.filter((d) => !d._id.startsWith('drafts.') && d.status === 'approved').map((d) => d._id)
  if (approved.length && !opts.reviseApproved) throw new ApprovedConflictError(approved)
  return existing
}

/** Published ids that are approved, among `existing`. */
export function approvedIds(existing: ExistingDoc[]): string[] {
  return existing.filter((d) => !d._id.startsWith('drafts.') && d.status === 'approved').map((d) => d._id)
}

type Ref = { _type: 'reference'; _ref: string; _key?: string; _weak?: true; _strengthenOnPublish?: { type: string } }

/** Strong reference to a published document, otherwise weak until publish (what Studio does). */
function ref(id: string, type: string, published: Set<string>, key?: string): Ref {
  const r: Ref = { _type: 'reference', _ref: id }
  if (key) r._key = key
  if (!published.has(id)) {
    r._weak = true
    r._strengthenOnPublish = { type }
  }
  return r
}

const key = (s: string) => s.replace(/[^a-zA-Z0-9_-]/g, '-')

export interface BuildInput {
  plan: Plan
  day: PlanDay
  draft: Draft
  review: Review
  region: { _id: string; published: boolean }
  /** Published ids that already exist (referenced strongly). */
  published: Set<string>
}

/** The draft documents for one day, plus stale draft ids to delete. */
export function buildDraftDocuments(input: BuildInput): { docs: SanityDoc[]; deleteIds: string[] } {
  const { plan, day, draft, review } = input
  const ids = docIds(plan.region, day.number)
  const pub = new Set(input.published)
  if (input.region.published) pub.add(input.region._id)
  const common = { status: DRAFT_STATUS, explanationLang: 'en' }
  const report = (prefix: string | ((t: string) => boolean), editorNotes?: string[]) =>
    formatReport(review, {
      targets: typeof prefix === 'string' ? (t) => t === prefix : prefix,
      editorNotes,
    })

  const words: SanityDoc[] = draft.words.map((w) => {
    const doc: SanityDoc = {
      _id: draftId(ids.word(w.wordId)),
      _type: 'word',
      ...common,
      wordId: w.wordId,
      italian: w.italian,
      english: w.english,
      partOfSpeech: w.partOfSpeech,
      ipa: w.ipa,
      exampleIt: w.exampleIt,
      exampleEn: w.exampleEn,
      reviewReport: report(`word:${w.wordId}`),
    }
    if (w.article) doc.article = w.article
    return doc
  })
  const wordRef = (wordId: string, k?: string) => ref(ids.word(wordId), 'word', pub, k)

  const story: SanityDoc = {
    _id: draftId(ids.story),
    _type: 'story',
    ...common,
    title: draft.story.title,
    category: day.category,
    body: draft.story.body,
    reviewReport: report('story', ['Add a poster-style cover illustration.']),
  }
  if (draft.story.translationEn.trim()) story.translationEn = draft.story.translationEn

  let game: SanityDoc
  if (day.game === 'painting') {
    const p = day.painting!
    game = {
      _id: draftId(ids.game),
      _type: 'paintingWordGame',
      ...common,
      title: draft.game.title,
      artworkTitle: p.title,
      artist: p.artist,
      year: p.year,
      hotspots: draft.game.hotspots.map((h, i) => ({
        _key: `h${i + 1}`,
        _type: 'hotspot',
        box: h.box,
        correctWord: ref(ids.word(h.correctWordId), 'word', pub),
        optionWords: h.optionWordIds.map((id) => wordRef(id, key(id))),
      })),
      storyAfter: draft.game.storyAfter,
      reviewReport: report('game', [
        `Upload the public-domain image of "${p.title}" (${p.artist}, ${p.year}) from ${p.imageSource} and confirm its licence.`,
        'Hotspot boxes are a model guess: check each one against the uploaded image and adjust.',
      ]),
    }
  } else {
    game = {
      _id: draftId(ids.game),
      _type: 'wordMatchGame',
      ...common,
      title: draft.game.title,
      items: draft.words.map((w) => ({ _key: key(w.wordId), _type: 'wordMatchItem', word: wordRef(w.wordId) })),
      listenRound: day.listenRound,
      reviewReport: report('game', ['Optional: add a picture to items that have a clear image (items without one show as text cards).']),
    }
  }

  const culture: SanityDoc[] = draft.cultureNotes.map((c, i) => ({
    _id: draftId(ids.culture(i + 1)),
    _type: 'cultureNote',
    ...common,
    title: c.title,
    body: c.body,
    reviewReport: report(`culture:${i + 1}`),
  }))

  const chat: SanityDoc = {
    _id: draftId(ids.chat),
    _type: 'chatScenario',
    ...common,
    giuliaRole: draft.chat.giuliaRole,
    userTask: draft.chat.userTask,
    targetWords: draft.words.map((w) => wordRef(w.wordId, key(w.wordId))),
    targetPhrases: draft.chat.targetPhrases,
    cultureNotes: culture.map((c, i) => ref(ids.culture(i + 1), 'cultureNote', pub, `c${i + 1}`)),
    reviewReport: report('chat'),
  }

  const dayDoc: SanityDoc = {
    _id: draftId(ids.day),
    _type: 'day',
    ...common,
    region: ref(input.region._id, 'region', pub),
    number: day.number,
    theme: day.theme,
    words: draft.words.map((w) => wordRef(w.wordId, key(w.wordId))),
    story: ref(ids.story, 'story', pub),
    game: ref(ids.game, game._type, pub),
    chatScenario: ref(ids.chat, 'chatScenario', pub),
    grammarFocus: day.grammarFocus,
    noticeQuestion: draft.notice.question,
    noticeRule: draft.notice.rule,
    patterns: draft.patterns.map((p, i) => ({ _key: `p${i + 1}`, _type: 'pattern', italian: p.italian, english: p.english })),
    reviewReport: formatReport(review, {
      editorNotes: [
        'Review and approve every linked document (words, story, game, chat, culture notes); the app shows only approved ones.',
        'Narrate approved stories and words with `npm --prefix tools/content run narrate`.',
      ],
    }),
  }

  const deleteIds: string[] = []
  for (let n = culture.length + 1; n <= MAX_CULTURE_NOTES; n++) deleteIds.push(draftId(ids.culture(n)))

  return { docs: [dayDoc, story, game, chat, ...words, ...culture], deleteIds }
}

/** Writes drafts. Guards: draft ids only, never `approved`. */
export async function writeDrafts(store: ContentStore, docs: SanityDoc[], deleteIds: string[]): Promise<void> {
  for (const d of docs) {
    if (!d._id.startsWith('drafts.')) throw new Error(`Refusing to write non-draft id ${d._id}; only drafts.* ids are written.`)
    if (d.status === 'approved') throw new Error(`Refusing to write ${d._id} as approved; only the editor approves content.`)
  }
  for (const id of deleteIds) {
    if (!id.startsWith('drafts.')) throw new Error(`Refusing to delete non-draft id ${id}; only drafts.* ids are deleted.`)
  }
  await store.commit(docs, deleteIds)
}


/** ContentStore backed by @sanity/client. Create the client with `perspective: 'raw'`. */
export class SanitySdkStore implements ContentStore {
  constructor(private readonly client: SanityClient) {}

  async getDocuments(ids: string[]): Promise<ExistingDoc[]> {
    return this.client.fetch(`*[_id in $ids]{_id, _type, status}`, { ids })
  }

  async fetchDocs(ids: string[]): Promise<Record<string, any>[]> {
    return this.client.fetch(`*[_id in $ids]`, { ids })
  }

  async findRegion(slug: string) {
    const rows: { _id: string }[] = await this.client.fetch(`*[_type == "region" && slug.current == $slug]{_id}`, { slug })
    if (!rows.length) return null
    const published = rows.find((r) => !r._id.startsWith('drafts.'))
    return { _id: publishedId((published ?? rows[0])._id), published: Boolean(published) }
  }

  async findWordsByWordId(wordIds: string[]) {
    return this.client.fetch(`*[_type == "word" && wordId in $wordIds]{_id, wordId}`, { wordIds })
  }

  async commit(docs: SanityDoc[], deleteIds: string[]): Promise<void> {
    let tx = this.client.transaction()
    for (const d of docs) tx = tx.createOrReplace(d)
    for (const id of deleteIds) tx = tx.delete(id)
    await tx.commit()
  }

  async createIfAbsent(doc: SanityDoc): Promise<void> {
    await this.client.create(doc)
  }

  async uploadAudio(bytes: Buffer, filename: string): Promise<string> {
    const asset = await this.client.assets.upload('file', bytes, { filename, contentType: 'audio/mpeg' })
    return asset._id
  }

  async patch(id: string, set: Record<string, unknown>, ifRevisionId?: string): Promise<void> {
    let p = this.client.patch(id).set(set)
    if (ifRevisionId) p = p.ifRevisionId(ifRevisionId)
    await p.commit()
  }
}
