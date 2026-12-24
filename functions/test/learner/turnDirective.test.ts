import { describe, expect, it } from 'vitest'
import { shouldWrapUp, turnInstruction } from '../../src/learner/turnDirective.js'

const err = { span: 'io è', corrected: 'io sono', severity: 'medium' as const, tag: 'essere_person', onTodayConcept: true }

describe('turnInstruction', () => {
  it('no correction: Gatto must not correct', () => {
    expect(turnInstruction({ decision: { action: 'none', showRuleCard: false }, wrapUp: false })).toMatch(/Do not correct/)
  })

  it('recast: use the right form naturally, never point at the mistake', () => {
    const t = turnInstruction({ decision: { action: 'recast', error: { ...err, onTodayConcept: false }, showRuleCard: false }, wrapUp: false })
    expect(t).toContain('io sono')
    expect(t).toMatch(/naturally/i)
    expect(t).toMatch(/do not point out/i)
  })

  it('elicit: no answer, a short nudge to self-correct', () => {
    const t = turnInstruction({ decision: { action: 'elicit', error: err, showRuleCard: true }, wrapUp: false, conceptName: 'Essere' })
    expect(t).toContain('"io è"')
    expect(t).toMatch(/do not give the answer/i)
    expect(t).not.toContain('io sono')
    expect(t).toContain('Essere')
  })

  it('confirm: ask "Did you mean"', () => {
    const t = turnInstruction({
      decision: { action: 'confirm', error: { ...err, severity: 'high' }, showRuleCard: false },
      wrapUp: false,
      didYouMean: 'Io sono stanco?',
    })
    expect(t).toContain('Did you mean "Io sono stanco?"')
  })

  it('always asks for a short reply', () => {
    expect(turnInstruction({ decision: { action: 'none', showRuleCard: false }, wrapUp: false })).toMatch(/at most two short sentences/)
  })

  it('wrap-up overrides: goodbye with the end marker; otherwise never end', () => {
    expect(turnInstruction({ decision: { action: 'none', showRuleCard: false }, wrapUp: true })).toContain('<end/>')
    expect(turnInstruction({ decision: { action: 'none', showRuleCard: false }, wrapUp: false })).toMatch(/do not say goodbye/i)
  })
})

describe('shouldWrapUp (the Director decides when the chat ends)', () => {
  const base = { taskComplete: false, userTurns: 2, elapsedSecs: 60, maxCallSeconds: 300, maxUserTurns: 40 }
  it('keeps going while the task is open', () => expect(shouldWrapUp(base)).toBe(false))
  it('wraps up once the task is done and the learner has spoken a few times', () => {
    expect(shouldWrapUp({ ...base, taskComplete: true })).toBe(false)
    expect(shouldWrapUp({ ...base, taskComplete: true, userTurns: 3 })).toBe(true)
  })
  it('wraps up near the time or turn limit', () => {
    expect(shouldWrapUp({ ...base, elapsedSecs: 275 })).toBe(true)
    expect(shouldWrapUp({ ...base, userTurns: 39 })).toBe(true)
  })
})
