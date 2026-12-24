import { describe, expect, it } from 'vitest'
import { directLesson, correctionStyleText } from '../../src/learner/director.js'
import { newMastery, updateMastery, type Mastery } from '../../src/learner/mastery.js'

const now = new Date('2026-12-24T10:00:00Z')
const later = new Date('2026-12-30T10:00:00Z')
const essere = { id: 'it.essere.present', name: 'Essere', ruleEn: 'Sono, sei, è.' }

function mastered(id: string, n: number, outcome: 'correct_use' | 'error' = 'correct_use', name = id): Mastery & { name: string } {
  let m = newMastery(id, now)
  for (let i = 0; i < n; i++) m = updateMastery(m, { outcome, errorTag: outcome === 'error' ? `${id}_tag` : undefined }, now)
  return { ...m, name }
}

describe('directLesson', () => {
  it('a new learner on a new concept gets soft corrections and the task as the win', () => {
    const p = directLesson({ cefr: 'A0', dayConcepts: [essere], mastery: [], userTask: 'Introduce yourself.', now })
    expect(p.correctionStyle).toBe('soft')
    expect(p.reviewConcepts).toEqual([])
    expect(p.winCondition).toBe('Introduce yourself. Use Essere at least twice.')
  })

  it('reviews due concepts with errors, weakest first, at most two, never today\'s', () => {
    const p = directLesson({
      cefr: 'A1',
      dayConcepts: [essere],
      mastery: [
        mastered('it.avere', 2, 'error', 'Avere'),
        mastered('it.articles', 1, 'error', 'Articles'),
        mastered('it.plural', 3, 'correct_use', 'Plurals'),
        mastered('it.essere.present', 2, 'error', 'Essere'),
        mastered('it.c_e', 1, 'error', "C'è"),
      ],
      now: later,
    })
    expect(p.reviewConcepts.map((c) => c.id)).toHaveLength(2)
    expect(p.reviewConcepts.map((c) => c.id)).not.toContain('it.essere.present')
    expect(p.reviewConcepts.map((c) => c.id)).not.toContain('it.plural')
    expect(p.reviewConcepts[0].id).toBe('it.avere')
    expect(p.reviewConcepts[0].recentErrorTags).toEqual(['it.avere_tag'])
  })

  it('strict once today\'s concepts are known, but never strict at A0', () => {
    const strong = [mastered('it.essere.present', 8)]
    expect(directLesson({ cefr: 'A2', dayConcepts: [essere], mastery: strong, now }).correctionStyle).toBe('strict')
    expect(directLesson({ cefr: 'A0', dayConcepts: [essere], mastery: strong, now }).correctionStyle).toBe('balanced')
  })

  it('free chat (no concepts) is balanced with no extra win condition', () => {
    const p = directLesson({ cefr: 'A1', dayConcepts: [], mastery: [], now })
    expect(p.correctionStyle).toBe('balanced')
    expect(p.winCondition).toBe('Keep the conversation going.')
  })

  it('every style has an instruction', () => {
    for (const s of ['soft', 'balanced', 'strict'] as const) expect(correctionStyleText(s).length).toBeGreaterThan(20)
  })
})
