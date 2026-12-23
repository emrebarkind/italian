import { describe, expect, it } from 'vitest'
import { loadPlan, planDay } from '../plan'
import { buildDraftDocuments, docIds, SanitySdkStore, writeDrafts } from '../sanity'
import { parseDraft } from '../schema'
import { FakeStore, FIXTURE_PLAN, day2Draft, day2Review, day5Draft } from './helpers'

const plan = await loadPlan(FIXTURE_PLAN)

function build(dayNumber: 2 | 5) {
  const day = planDay(plan, dayNumber)
  const r = parseDraft(JSON.stringify(dayNumber === 2 ? day2Draft() : day5Draft()), { plan, day })
  if (!r.ok) throw new Error(r.errors.join('\n'))
  return buildDraftDocuments({
    plan,
    day,
    draft: r.value,
    review: day2Review(),
    region: { _id: 'region-rome', published: true },
    published: new Set(),
  })
}

describe('docIds', () => {
  it('is deterministic', () => {
    const ids = docIds('rome', 2)
    expect(ids.day).toBe('day-rome-2')
    expect(ids.word('w_per_favore')).toBe('word-rome-2-per-favore')
    expect(ids.culture(1)).toBe('culture-rome-2-1')
  })
})

describe('buildDraftDocuments', () => {
  it('shapes a word-match day like the cms schema and app GROQ expect', () => {
    const { docs } = build(2)
    const byId = Object.fromEntries(docs.map((d) => [d._id, d]))
    const day = byId['drafts.day-rome-2']
    expect(day).toMatchObject({ _type: 'day', number: 2, theme: 'Al bar', explanationLang: 'en', status: 'in_review' })
    expect(day.region).toMatchObject({ _type: 'reference', _ref: 'region-rome' })
    expect(day.words.map((w: any) => w._ref)).toContain('word-rome-2-caffe')
    expect(day.story).toMatchObject({ _ref: 'story-rome-2', _weak: true, _strengthenOnPublish: { type: 'story' } })
    expect(day.game._ref).toBe('game-rome-2')
    expect(day.chatScenario._ref).toBe('chat-rome-2')

    const game = byId['drafts.game-rome-2']
    expect(game._type).toBe('wordMatchGame')
    expect(game.listenRound).toBe(true)
    expect(game.items).toHaveLength(5)
    expect(game.items[0]).toMatchObject({ _type: 'wordMatchItem', word: { _ref: 'word-rome-2-caffe' } })
    expect(game.items[0].image).toBeUndefined()
    expect(JSON.stringify(game.reviewReport)).toMatch(/Optional: add a picture/)
    expect(JSON.stringify(game.reviewReport)).not.toMatch(/required before publishing/)

    const story = byId['drafts.story-rome-2']
    expect(story).toMatchObject({ _type: 'story', category: 'Food' })
    expect(story.body).toContain('[[w_caffe|un caffè]]')

    const word = byId['drafts.word-rome-2-acqua']
    expect(word).toMatchObject({ _type: 'word', wordId: 'w_acqua', article: "l'" })
    expect(byId['drafts.word-rome-2-vorrei'].article).toBeUndefined()

    const chat = byId['drafts.chat-rome-2']
    expect(chat._type).toBe('chatScenario')
    expect(chat.targetWords).toHaveLength(5)
    expect(chat.cultureNotes[0]._ref).toBe('culture-rome-2-1')

    for (const d of docs) {
      for (const [k, v] of Object.entries(d)) {
        if (Array.isArray(v) && v.length && typeof v[0] === 'object') {
          for (const item of v) expect(item._key, `${d._id}.${k}`).toBeTruthy()
        }
      }
    }
  })

  it('uses strong references to documents that are already published', () => {
    const day = planDay(plan, 2)
    const r = parseDraft(JSON.stringify(day2Draft()), { plan, day })
    if (!r.ok) throw new Error()
    const { docs } = buildDraftDocuments({
      plan,
      day,
      draft: r.value,
      review: day2Review(),
      region: { _id: 'region-rome', published: true },
      published: new Set(['story-rome-2']),
    })
    const d = docs.find((x) => x._id === 'drafts.day-rome-2')!
    expect(d.story._weak).toBeUndefined()
    expect(d.words[0]._weak).toBe(true)
  })

  it('takes artwork facts from the plan for a painting day and tells the editor what to add', () => {
    const { docs } = build(5)
    const game = docs.find((d) => d._id === 'drafts.game-rome-5')!
    expect(game).toMatchObject({
      _type: 'paintingWordGame',
      artworkTitle: 'The Calling of Saint Matthew',
      artist: 'Caravaggio',
      year: '1600',
    })
    expect(game.hotspots[0]).toMatchObject({
      _type: 'hotspot',
      box: { x: 0.1, y: 0.2, w: 0.2, h: 0.2 },
      correctWord: { _ref: 'word-rome-5-mano' },
    })
    expect(game.hotspots[0].optionWords.map((o: any) => o._ref)).toEqual(['word-rome-5-luce', 'word-rome-5-uomo'])
    expect(game.reviewReport).toContain('commons.wikimedia.org')
  })

  it('lists stale culture-note drafts to delete', () => {
    const { deleteIds } = build(2)
    expect(deleteIds).toEqual(['drafts.culture-rome-2-2', 'drafts.culture-rome-2-3'])
  })
})

describe('writeDrafts', () => {
  it('never writes a non-draft id or an approved status', async () => {
    const store = new FakeStore()
    const { docs } = build(2)
    await expect(writeDrafts(store, [{ ...docs[0], status: 'approved' }], [])).rejects.toThrow(/approved/)
    await expect(writeDrafts(store, [{ ...docs[0], _id: 'day-rome-2' }], [])).rejects.toThrow(/drafts\./)
    await expect(writeDrafts(store, docs, ['culture-rome-2-2'])).rejects.toThrow(/drafts\./)
    expect(store.commits).toHaveLength(0)
  })
})

describe('SanitySdkStore', () => {
  it('commits createOrReplace + delete in one transaction', async () => {
    const ops: string[] = []
    const tx = {
      createOrReplace(d: any) {
        ops.push(`put ${d._id}`)
        return tx
      },
      delete(id: string) {
        ops.push(`del ${id}`)
        return tx
      },
      async commit() {
        ops.push('commit')
        return {}
      },
    }
    const store = new SanitySdkStore({ transaction: () => tx } as any)
    await store.commit([{ _id: 'drafts.a', _type: 'x', status: 'in_review' }], ['drafts.b'])
    expect(ops).toEqual(['put drafts.a', 'del drafts.b', 'commit'])
  })
})
