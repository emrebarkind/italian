import { describe, expect, it } from 'vitest'
import { decideCorrection, SESSION_CORRECTION_CAP, type TurnError } from '../../src/learner/correctionPolicy.js'

const side: TurnError = { span: 'un amica', corrected: "un'amica", severity: 'low', tag: 'article_elision', onTodayConcept: false }
const sideMid: TurnError = { span: 'ho andato', corrected: 'sono andato', severity: 'medium', tag: 'aux_avere_instead_of_essere', onTodayConcept: false }
const target: TurnError = { span: 'io è', corrected: 'io sono', severity: 'medium', tag: 'essere_person', onTodayConcept: true }
const high: TurnError = { span: 'io volere conto', corrected: 'vorrei il conto', severity: 'high', tag: 'meaning', onTodayConcept: false }

const base = { cefr: 'A1', earlierTags: [] as string[], correctionsSoFar: 0, elicitedTags: [] as string[] }

describe('decideCorrection (owner rule + architecture matrix)', () => {
  it('no errors, nothing to do', () => {
    expect(decideCorrection({ ...base, style: 'strict', errors: [] }).action).toBe('none')
  })

  it('errors outside today\'s target: a natural recast in every style', () => {
    for (const style of ['soft', 'balanced', 'strict'] as const) {
      expect(decideCorrection({ ...base, style, errors: [side] }).action).toBe('recast')
      expect(decideCorrection({ ...base, style, errors: [sideMid] }).action).toBe('recast')
    }
  })

  it('errors on today\'s target: elicit a self-correction, not the answer', () => {
    for (const style of ['soft', 'balanced', 'strict'] as const) {
      expect(decideCorrection({ ...base, style, errors: [target] })).toMatchObject({ action: 'elicit', error: target })
    }
  })

  it('a target error already elicited this session: give the answer with a short reason', () => {
    const again = { ...base, elicitedTags: [target.tag], earlierTags: [target.tag] }
    expect(decideCorrection({ ...again, style: 'balanced', errors: [target] }).action).toBe('explain')
  })

  it('meaning broken: "did you mean" in every style; strict adds the rule card', () => {
    expect(decideCorrection({ ...base, style: 'soft', errors: [high] })).toMatchObject({ action: 'confirm', showRuleCard: false })
    expect(decideCorrection({ ...base, style: 'strict', errors: [high] })).toMatchObject({ action: 'confirm', showRuleCard: true })
  })

  it('the meaning-breaking error wins, then today\'s target, then the rest', () => {
    expect(decideCorrection({ ...base, style: 'balanced', errors: [side, high, target] }).error).toBe(high)
    expect(decideCorrection({ ...base, style: 'balanced', errors: [sideMid, target] }).error).toBe(target)
  })

  it('a repeated side error is recast with the rule card from balanced up', () => {
    const again = { ...base, earlierTags: [sideMid.tag] }
    expect(decideCorrection({ ...again, style: 'soft', errors: [sideMid] })).toMatchObject({ action: 'recast', showRuleCard: false })
    expect(decideCorrection({ ...again, style: 'balanced', errors: [sideMid] })).toMatchObject({ action: 'recast', showRuleCard: true })
  })

  it('after the session cap: soft stops, balanced only high, strict medium and high', () => {
    const capped = { ...base, correctionsSoFar: SESSION_CORRECTION_CAP }
    expect(decideCorrection({ ...capped, style: 'soft', errors: [high] }).action).toBe('none')
    expect(decideCorrection({ ...capped, style: 'balanced', errors: [target] }).action).toBe('none')
    expect(decideCorrection({ ...capped, style: 'balanced', errors: [high] }).action).toBe('confirm')
    expect(decideCorrection({ ...capped, style: 'strict', errors: [target] }).action).toBe('elicit')
    expect(decideCorrection({ ...capped, style: 'strict', errors: [side] }).action).toBe('none')
  })

  it('beginners see the rule card when eliciting; B1 does not', () => {
    expect(decideCorrection({ ...base, cefr: 'A0', style: 'balanced', errors: [target] }).showRuleCard).toBe(true)
    expect(decideCorrection({ ...base, cefr: 'B1', style: 'balanced', errors: [target] }).showRuleCard).toBe(false)
  })
})
