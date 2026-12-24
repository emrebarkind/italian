import { describe, expect, it } from 'vitest'
import { checkDayDrafts, getDayDrafts, putDayDrafts } from '../editor'
import { loadPlan, planDay } from '../plan'
import { FakeStore, FIXTURE_PLAN, filler } from './helpers'

const plan = await loadPlan(FIXTURE_PLAN)
const day = planDay(plan, 2)
const ids = ['w_caffe', 'w_cornetto', 'w_acqua', 'w_conto', 'w_vorrei']
const marked = ids.map((id) => `[[${id}|${id.slice(2)}]]`).join(' ')
const body = `Marco says ${marked}! "[[w_caffe|Caffè]]?" ${filler(200)}.`
const sentences = [
  { _key: 's1', _type: 'storySentence', italian: `Marco says ${ids.map((id) => id.slice(2)).join(' ')}!`, english: 'Marco orders.' },
  // A lowercase dialogue tag continues the quoted question: one sentence.
  { _key: 's2', _type: 'storySentence', italian: `"Caffè?" ${filler(200)}.`, english: '"Coffee?" Words.' },
]

function goodDocs(): Record<string, any>[] {
  return [
    {
      _id: 'drafts.day-rome-2', _type: 'day', status: 'in_review', _rev: 'r1',
      goalEn: 'Ask for something politely',
      grammarFocus: 'vorrei + un / una',
      noticeQuestion: 'What comes after "vorrei"?',
      noticeRule: 'Put the thing you want after vorrei.',
      bridge: 'In English you say "I would like" to be polite. Vorrei is the same word.',
      patterns: [
        {
          _key: 'p1', _type: 'pattern', italian: 'Vorrei un caffè, per favore.', english: "I'd like a coffee, please.",
          variantItalian: 'Vorrei un cornetto, per favore.', variantEnglish: "I'd like a croissant, please.",
        },
        {
          _key: 'p2', _type: 'pattern', italian: 'Il conto, per favore.', english: 'The bill, please.',
          variantItalian: "L'acqua, per favore.", variantEnglish: 'The water, please.',
        },
      ],
    },
    { _id: 'drafts.story-rome-2', _type: 'story', status: 'in_review', body, sentences },
    {
      _id: 'drafts.chat-rome-2', _type: 'chatScenario', status: 'in_review',
      targetPhrases: ['Vorrei un caffè, per favore.', 'Il conto, per favore.'],
    },
    { _id: 'drafts.word-rome-2-caffe', _type: 'word', status: 'in_review', wordId: 'w_caffe', ipa: '/kafˈfɛ/' },
  ]
}

describe('editor', () => {
  it('get returns the day drafts only', async () => {
    const store = new FakeStore()
    for (const d of goodDocs()) store.docs.set(d._id, d)
    store.docs.set('story-rome-2', { _id: 'story-rome-2', _type: 'story', status: 'approved', body: 'old' })
    const docs = await getDayDrafts(store, plan, day)
    expect(docs.map((d) => d._id).sort()).toEqual(goodDocs().map((d) => d._id).sort())
  })

  it('check passes a clean day', () => {
    expect(checkDayDrafts(goodDocs(), plan, day)).toEqual([])
  })

  it('check finds the problems the reviewer flagged', () => {
    const docs = goodDocs()
    docs[0].noticeQuestion = '  '
    docs[0].noticeRule = 'One. Two. Three. Four.'
    docs[0].patterns = docs[0].patterns.slice(0, 1)
    docs[1].body = `[[w_caffe|caffè]] [[w_pizza|pizza]] ${filler(20)}`
    docs[2].targetPhrases = []
    docs[3].ipa = '/ˈluːtʃe/'
    const issues = checkDayDrafts(docs, plan, day).join('\n')
    expect(issues).toMatch(/noticeQuestion/)
    expect(issues).toMatch(/noticeRule.*3 sentences/)
    expect(issues).toMatch(/patterns/)
    expect(issues).toMatch(/w_pizza/)
    expect(issues).toMatch(/w_cornetto.*not marked/)
    expect(issues).toMatch(/150-400/)
    expect(issues).toMatch(/targetPhrases.*Vorrei/)
    expect(issues).toMatch(/ipa.*ː/)
  })

  it('check wants a short bridge', () => {
    const docs = goodDocs()
    delete docs[0].bridge
    expect(checkDayDrafts(docs, plan, day)).toEqual(['drafts.day-rome-2: bridge is empty.'])
    docs[0].bridge = 'x'.repeat(241)
    expect(checkDayDrafts(docs, plan, day)).toEqual([
      'drafts.day-rome-2: bridge is 241 characters; it must be at most 240.',
    ])
  })

  it('check wants an English goal', () => {
    const docs = goodDocs()
    delete docs[0].goalEn
    expect(checkDayDrafts(docs, plan, day)).toEqual(['drafts.day-rome-2: goalEn is empty.'])
    docs[0].goalEn = '  '
    expect(checkDayDrafts(docs, plan, day)).toEqual(['drafts.day-rome-2: goalEn is empty.'])
  })

  it('check wants a variant for every pattern', () => {
    const docs = goodDocs()
    delete docs[0].patterns[0].variantItalian
    docs[0].patterns[1].variantEnglish = '  '
    expect(checkDayDrafts(docs, plan, day)).toEqual([
      'drafts.day-rome-2: pattern "Vorrei un caffè, per favore." has no variantItalian.',
      'drafts.day-rome-2: pattern "Il conto, per favore." has no variantEnglish.',
    ])
  })

  it('check wants one translation per story sentence', () => {
    const docs = goodDocs()
    delete docs[1].sentences
    expect(checkDayDrafts(docs, plan, day)).toEqual([
      'drafts.story-rome-2: sentences is empty; add one entry per story sentence (2).',
    ])
    docs[1].sentences = sentences.slice(0, 1)
    expect(checkDayDrafts(docs, plan, day)).toEqual([
      'drafts.story-rome-2: sentences has 1 entries; the story has 2 sentences.',
    ])
  })

  it('check matches each entry to its sentence, ignoring case, accents and punctuation', () => {
    const docs = goodDocs()
    docs[1].sentences = structuredClone(sentences)
    docs[1].sentences[1].italian = sentences[1].italian.toUpperCase().replace('È', 'E').replace(/[?"!.]/g, '')
    expect(checkDayDrafts(docs, plan, day)).toEqual([])
    docs[1].sentences[0].italian = 'Marco orders.'
    docs[1].sentences[1].english = ''
    expect(checkDayDrafts(docs, plan, day)).toEqual([
      `drafts.story-rome-2: sentences[1].italian "Marco orders." does not match story sentence 1 "${sentences[0].italian}".`,
      'drafts.story-rome-2: sentences[2].english is empty.',
    ])
  })

  it('check skips story "sentences" with no words', () => {
    const docs = goodDocs()
    docs[1].body = `${body} "`
    expect(checkDayDrafts(docs, plan, day)).toEqual([])
  })

  it('an ellipsis is one sentence, not three', () => {
    const docs = goodDocs()
    docs[1].body = `${body} Wait...`
    docs[1].sentences = [...sentences, { _key: 's3', italian: 'Wait...', english: 'Wait...' }]
    expect(checkDayDrafts(docs, plan, day)).toEqual([])
  })

  it('check reports a missing day draft and approved drafts', () => {
    const docs = goodDocs().slice(1)
    docs[0].status = 'approved'
    const issues = checkDayDrafts(docs, plan, day).join('\n')
    expect(issues).toMatch(/drafts\.day-rome-2.*missing/)
    expect(issues).toMatch(/approved/)
  })

  it('put writes drafts without system fields and refuses anything else', async () => {
    const store = new FakeStore()
    await putDayDrafts(store, goodDocs())
    const written = store.commits[0].docs
    expect(written.every((d) => d._id.startsWith('drafts.'))).toBe(true)
    expect(written[0]).not.toHaveProperty('_rev')
    await expect(putDayDrafts(store, [{ _id: 'story-rome-2', _type: 'story', status: 'in_review' }])).rejects.toThrow(/drafts/)
    await expect(
      putDayDrafts(store, [{ _id: 'drafts.story-rome-2', _type: 'story', status: 'approved' }]),
    ).rejects.toThrow(/approved/)
  })
})
