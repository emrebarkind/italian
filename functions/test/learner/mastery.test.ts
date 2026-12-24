import { describe, expect, it } from 'vitest'
import { BKT, INITIAL_STABILITY_DAYS, newMastery, updateMastery } from '../../src/learner/mastery.js'

const now = new Date('2026-12-24T10:00:00Z')
const days = (d: Date) => (d.getTime() - now.getTime()) / 86_400_000

describe('updateMastery', () => {
  it('starts from the BKT prior', () => {
    const m = newMastery('it.essere.present', now)
    expect(m.pKnown).toBe(BKT.pInit)
    expect(m.attempts).toBe(0)
    expect(m.stabilityDays).toBe(INITIAL_STABILITY_DAYS)
  })

  it('a correct use raises mastery and stretches the next review', () => {
    const m = updateMastery(newMastery('c', now), { outcome: 'correct_use' }, now)
    expect(m.pKnown).toBeGreaterThan(BKT.pInit)
    expect(m.correct).toBe(1)
    expect(m.stabilityDays).toBeGreaterThan(INITIAL_STABILITY_DAYS)
    expect(days(m.due)).toBeCloseTo(m.stabilityDays)
  })

  it('an error lowers mastery, resets the interval and remembers the tag', () => {
    let m = newMastery('c', now)
    for (let i = 0; i < 4; i++) m = updateMastery(m, { outcome: 'correct_use' }, now)
    const before = m.pKnown
    m = updateMastery(m, { outcome: 'error', errorTag: 'aux_avere_instead_of_essere' }, now)
    expect(m.pKnown).toBeLessThan(before)
    expect(m.errors).toBe(1)
    expect(m.stabilityDays).toBe(INITIAL_STABILITY_DAYS)
    expect(days(m.due)).toBeCloseTo(INITIAL_STABILITY_DAYS)
    expect(m.recentErrorTags).toEqual(['aux_avere_instead_of_essere'])
  })

  it('keeps the 5 newest distinct error tags', () => {
    let m = newMastery('c', now)
    for (const t of ['a', 'b', 'a', 'c', 'd', 'e', 'f']) m = updateMastery(m, { outcome: 'error', errorTag: t }, now)
    expect(m.recentErrorTags).toEqual(['f', 'e', 'd', 'c', 'a'])
  })

  it('stays a probability', () => {
    let m = newMastery('c', now)
    for (let i = 0; i < 50; i++) m = updateMastery(m, { outcome: 'correct_use' }, now)
    expect(m.pKnown).toBeLessThanOrEqual(1)
    for (let i = 0; i < 50; i++) m = updateMastery(m, { outcome: 'error' }, now)
    expect(m.pKnown).toBeGreaterThanOrEqual(0)
  })
})
