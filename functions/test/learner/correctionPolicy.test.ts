import { describe, expect, it } from 'vitest'
import { decideCorrection, SESSION_CORRECTION_CAP, type TurnError } from '../../src/learner/correctionPolicy.js'

const low: TurnError = { span: 'un amica', corrected: "un'amica", severity: 'low', tag: 'article_elision', onTodayConcept: false }
const mid: TurnError = { span: 'ho andato', corrected: 'sono andato', severity: 'medium', tag: 'aux_avere_instead_of_essere', onTodayConcept: false }
const target: TurnError = { ...low, tag: 'essere_person', onTodayConcept: true }
const high: TurnError = { span: 'io volere conto', corrected: 'vorrei il conto', severity: 'high', tag: 'meaning', onTodayConcept: false }

const base = { cefr: 'A1', earlierTags: [] as string[], correctionsSoFar: 0 }

describe('decideCorrection (architecture decision matrix)', () => {
  it('no errors, nothing to do', () => {
    expect(decideCorrection({ ...base, style: 'strict', errors: [] }).action).toBe('none')
  })

  it('low severity off-target: summary only, except strict recasts', () => {
    expect(decideCorrection({ ...base, style: 'soft', errors: [low] }).action).toBe('none')
    expect(decideCorrection({ ...base, style: 'balanced', errors: [low] }).action).toBe('none')
    expect(decideCorrection({ ...base, style: 'strict', errors: [low] }).action).toBe('recast')
  })

  it('medium or on today\'s concept: soft waits, balanced recasts, strict explains with the rule card', () => {
    expect(decideCorrection({ ...base, style: 'soft', errors: [mid] }).action).toBe('none')
    expect(decideCorrection({ ...base, style: 'balanced', errors: [target] }).action).toBe('recast')
    const s = decideCorrection({ ...base, style: 'strict', errors: [mid] })
    expect(s).toMatchObject({ action: 'explain', showRuleCard: true, error: mid })
  })

  it('high severity: always confirm with "did you mean"; strict adds the rule card', () => {
    expect(decideCorrection({ ...base, style: 'soft', errors: [high] })).toMatchObject({ action: 'confirm', showRuleCard: false })
    expect(decideCorrection({ ...base, style: 'strict', errors: [high] })).toMatchObject({ action: 'confirm', showRuleCard: true })
  })

  it('the most severe error wins', () => {
    expect(decideCorrection({ ...base, style: 'balanced', errors: [low, high, mid] }).error).toBe(high)
  })

  it('a repeated error in this session: soft recasts, balanced recasts with the rule card, strict explains', () => {
    const again = { ...base, earlierTags: [mid.tag] }
    expect(decideCorrection({ ...again, style: 'soft', errors: [mid] }).action).toBe('recast')
    expect(decideCorrection({ ...again, style: 'balanced', errors: [mid] })).toMatchObject({ action: 'recast', showRuleCard: true })
    expect(decideCorrection({ ...again, style: 'strict', errors: [mid] }).action).toBe('explain')
  })

  it('after the session cap: soft stops, balanced only high, strict medium and high', () => {
    const capped = { ...base, correctionsSoFar: SESSION_CORRECTION_CAP }
    expect(decideCorrection({ ...capped, style: 'soft', errors: [high] }).action).toBe('none')
    expect(decideCorrection({ ...capped, style: 'balanced', errors: [mid] }).action).toBe('none')
    expect(decideCorrection({ ...capped, style: 'balanced', errors: [high] }).action).toBe('confirm')
    expect(decideCorrection({ ...capped, style: 'strict', errors: [mid] }).action).not.toBe('none')
    expect(decideCorrection({ ...capped, style: 'strict', errors: [low] }).action).toBe('none')
  })

  it('A0-A2 learners see the rule card on any explained or repeated correction', () => {
    expect(decideCorrection({ ...base, cefr: 'A0', style: 'balanced', errors: [target] }).showRuleCard).toBe(true)
    expect(decideCorrection({ ...base, cefr: 'B1', style: 'balanced', errors: [target] }).showRuleCard).toBe(false)
  })
})
