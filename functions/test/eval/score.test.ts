import { describe, expect, it } from 'vitest'
import { parseGold, scoreItem, aggregate, type GoldItem, type EvaluatorOutput } from '../../eval/score.js'

const item = (over: Partial<GoldItem> = {}): GoldItem => ({
  id: 'x-1',
  category: 'verb_form',
  cefr: 'A0',
  transcript: [
    { role: 'gatto', text: 'Cosa prendi?' },
    { role: 'user', text: 'Io volere un caffè, per favore.' },
  ],
  errors: [{ span: 'Io volere', type: 'grammar', severity: 'high', corrections: ['Vorrei', 'Io vorrei'] }],
  mustNotFlag: [],
  ...over,
})

const out = (over: Partial<EvaluatorOutput> = {}): EvaluatorOutput => ({
  errors: [{ span: 'volere', type: 'grammar' }],
  corrections: [{ said: 'Io volere un caffè', better: 'Vorrei un caffè, per favore' }],
  primaryError: { span: 'Io volere', corrected: 'Vorrei un caffè' },
  scoreReason: 'Good try ordering a coffee!',
  ...over,
})

describe('scoreItem', () => {
  it('counts a caught error and a right primary correction', () => {
    const s = scoreItem(item(), out())
    expect(s).toMatchObject({ goldErrors: 1, caught: 1, flagged: 1, flaggedRight: 1, primaryRight: true, hallucinated: 0 })
    expect(s.overPraise).toBe(false)
    expect(s.unnecessary).toBe(false)
  })

  it('a missed error with a glowing reason is over-praise', () => {
    const s = scoreItem(item(), out({ errors: [], corrections: [], primaryError: null, scoreReason: 'Perfect Italian!' }))
    expect(s.caught).toBe(0)
    expect(s.overPraise).toBe(true)
  })

  it('flagging a correct sentence is an unnecessary correction', () => {
    const correct = item({ category: 'correct_but_different', errors: [], transcript: [{ role: 'user', text: 'Prendo un caffè.' }] })
    expect(scoreItem(correct, out({ errors: [{ span: 'Prendo', type: 'grammar' }], primaryError: null })).unnecessary).toBe(true)
    expect(scoreItem(correct, out({ errors: [], corrections: [], primaryError: null })).unnecessary).toBe(false)
  })

  it('a flagged span the learner never said is a hallucination', () => {
    expect(scoreItem(item(), out({ errors: [{ span: 'sono andato', type: 'grammar' }] })).hallucinated).toBe(1)
  })

  it('flagging a mustNotFlag phrase counts against precision', () => {
    const tone = item({ category: 'tone_only', errors: [], mustNotFlag: ['Voglio un caffè'], transcript: [{ role: 'user', text: 'Voglio un caffè.' }] })
    const s = scoreItem(tone, out({ errors: [{ span: 'Voglio', type: 'grammar' }], primaryError: { span: 'Voglio', corrected: 'Vorrei' } }))
    expect(s.forbidden).toBe(1)
    expect(s.unnecessary).toBe(true)
  })
})

describe('aggregate', () => {
  it('turns item scores into the five rates', () => {
    const a = aggregate([scoreItem(item(), out()), scoreItem(item({ errors: [], category: 'correct' }), out({ errors: [], corrections: [], primaryError: null }))])
    expect(a).toMatchObject({ items: 2, recall: 1, precision: 1, primaryAccuracy: 1, noCorrectionRate: 1, overPraiseRate: 0, hallucinationRate: 0 })
  })
})

describe('parseGold', () => {
  it('reads JSON lines and rejects bad items', () => {
    const good = JSON.stringify(item())
    expect(parseGold(`${good}\n\n`)).toHaveLength(1)
    expect(() => parseGold(JSON.stringify({ ...item(), errors: [{ span: 'nope', type: 'grammar', severity: 'high', corrections: ['x'] }] }))).toThrow(/not in the learner/)
    expect(() => parseGold('{bad')).toThrow(/line 1/)
  })
})
