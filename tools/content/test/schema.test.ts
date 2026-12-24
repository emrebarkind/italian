import { describe, expect, it } from 'vitest'
import { STORY_MARKER, countStoryWords, markupToText } from '../../../cms/schemaTypes/storyBody'
import markerFixture from '../../../cms/schemaTypes/storyMarkers.fixture.json'
import { loadPlan, planDay } from '../plan'
import { draftJsonSchema, parseDraft, storyMarkerIds } from '../schema'
import { FIXTURE_PLAN, day2Draft, day5Draft, filler } from './helpers'

const plan = await loadPlan(FIXTURE_PLAN)
const day2 = planDay(plan, 2)
const day5 = planDay(plan, 5)

const parse = (draft: unknown, day = day2) => parseDraft(JSON.stringify(draft), { plan, day })

describe('story markup (shared with cms)', () => {
  it('uses the cms helpers', () => {
    expect(markupToText('Order [[w_caffe|un caffè]] at the bar.')).toBe('Order un caffè at the bar.')
    expect(countStoryWords('Order [[w_caffe|un caffè]] at the bar.')).toBe(6)
  })

  it('shares the marker regex with the cms', () => {
    for (const c of markerFixture.cases) {
      expect(storyMarkerIds(c.body)).toEqual(c.ids)
      expect(c.body.replace(STORY_MARKER, '$2')).toBe(c.text)
    }
  })

  it('lists marker ids', () => {
    expect(storyMarkerIds('a [[w_a|x]] b [[w_b|y z]] [[w_a|q]]')).toEqual(['w_a', 'w_b', 'w_a'])
  })
})

describe('parseDraft', () => {
  it('accepts a valid day', () => {
    const r = parse(day2Draft())
    expect(r.ok).toBe(true)
  })

  it('accepts a valid painting day', () => {
    expect(parse(day5Draft(), day5)).toMatchObject({ ok: true })
  })

  it('rejects non-JSON output', () => {
    const r = parseDraft('not json', { plan, day: day2 })
    expect(r.ok).toBe(false)
    if (!r.ok) expect(r.errors.join()).toMatch(/JSON/)
  })

  it('rejects output that does not match the schema', () => {
    const d = day2Draft()
    delete d.story.title
    const r = parse(d)
    expect(r.ok).toBe(false)
    if (!r.ok) expect(r.errors.join()).toMatch(/story\.title/)
  })

  it('rejects a story marker whose word id is not a day word', () => {
    const d = day2Draft()
    d.story.body += ' [[w_pizza|una pizza]]'
    const r = parse(d)
    expect(r.ok).toBe(false)
    if (!r.ok) expect(r.errors.join()).toMatch(/w_pizza/)
  })

  it('rejects a story that never marks a day word', () => {
    const d = day2Draft()
    d.story.body = d.story.body.replace('[[w_conto|il conto]]', 'the bill')
    const r = parse(d)
    expect(r.ok).toBe(false)
    if (!r.ok) expect(r.errors.join()).toMatch(/w_conto/)
  })

  it('rejects malformed markers', () => {
    const d = day2Draft()
    d.story.body += ' [[w_caffe un caffè]]'
    const r = parse(d)
    expect(r.ok).toBe(false)
    if (!r.ok) expect(r.errors.join()).toMatch(/[Mm]alformed/)
  })

  it('enforces 150-400 words', () => {
    const short = day2Draft()
    short.story.body = short.story.body.replace(filler(170), filler(10))
    expect(parse(short).ok).toBe(false)
    const long = day2Draft()
    long.story.body += ` ${filler(400)}`
    expect(parse(long).ok).toBe(false)
  })

  it('requires exactly one card per day word', () => {
    const d = day2Draft()
    d.words.pop()
    const r = parse(d)
    expect(r.ok).toBe(false)
    if (!r.ok) expect(r.errors.join()).toMatch(/w_vorrei/)
  })

  it('rejects a draft without a notice', () => {
    const d = day2Draft()
    delete d.notice
    expect(parse(d).ok).toBe(false)
  })

  it('rejects a blank notice', () => {
    const d = day2Draft()
    d.notice = { question: '  ', rule: ' ' }
    expect(parse(d).ok).toBe(false)
  })

  it('requires at least two patterns', () => {
    const d = day2Draft()
    d.patterns = d.patterns.slice(0, 1)
    expect(parse(d).ok).toBe(false)
  })

  it('requires the plan phrases in the chat scenario', () => {
    const d = day2Draft()
    d.chat.targetPhrases = ['Ciao!']
    const r = parse(d)
    expect(r.ok).toBe(false)
    if (!r.ok) expect(r.errors.join()).toMatch(/Il conto, per favore/)
  })

  it('validates painting hotspots', () => {
    const none = day5Draft()
    none.game.hotspots = []
    expect(parse(none, day5).ok).toBe(false)

    const outside = day5Draft()
    outside.game.hotspots[0].box = { x: 0.9, y: 0.2, w: 0.3, h: 0.2 }
    expect(parse(outside, day5).ok).toBe(false)

    const selfOption = day5Draft()
    selfOption.game.hotspots[0].optionWordIds = ['w_mano', 'w_luce']
    expect(parse(selfOption, day5).ok).toBe(false)
  })

  it('a word-match day has no hotspots', () => {
    const d = day2Draft()
    d.game.hotspots = day5Draft().game.hotspots
    expect(parse(d).ok).toBe(false)
  })

  it('requires 1-3 culture notes', () => {
    const d = day2Draft()
    d.cultureNotes = []
    expect(parse(d).ok).toBe(false)
  })
})

describe('draftJsonSchema', () => {
  it('is a plain JSON schema whose word ids are the day words', () => {
    const s = draftJsonSchema({ plan, day: day2 })
    expect(s.type).toBe('object')
    expect(s.additionalProperties).toBe(false)
    expect(JSON.stringify(s)).toContain('w_cornetto')
    expect(JSON.stringify(s)).not.toContain('w_quadro')
  })
})
