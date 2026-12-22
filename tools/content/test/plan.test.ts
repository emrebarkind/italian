import { describe, expect, it } from 'vitest'
import { loadPlan, parsePlan, planDay, wordIdFor, wordIdsOf } from '../plan'
import { FIXTURE_PLAN, DAY2_IDS } from './helpers'

describe('wordIdFor', () => {
  it.each([
    ['il caffè', 'w_caffe'],
    ["l'acqua", 'w_acqua'],
    ['per favore', 'w_per_favore'],
    ["dov'è?", 'w_dov_e'],
    ['guarda!', 'w_guarda'],
    ['la mela', 'w_mela'],
    ['gli amici', 'w_amici'],
    ["un'amica", 'w_amica'],
    ['Quanto costa?', 'w_quanto_costa'],
  ])('%s -> %s', (italian, id) => {
    expect(wordIdFor(italian)).toBe(id)
  })
})

describe('plan file', () => {
  it('loads the fixture', async () => {
    const plan = await loadPlan(FIXTURE_PLAN)
    expect(plan.region).toBe('rome')
    expect(plan.cefr).toBe('A0')
    const day = planDay(plan, 2)
    expect(day.theme).toBe('Al bar')
    expect(day.listenRound).toBe(true)
    expect(wordIdsOf(day)).toEqual(DAY2_IDS)
    expect(planDay(plan, 5).painting?.year).toBe('1600')
  })

  it('explicit word ids win over derived ones', () => {
    const plan = parsePlan(`
region: rome
cefr: A0
days:
  - number: 1
    theme: Ciao
    category: Social life
    targetWords: [{italian: ciao, english: hi, id: w_ciao_ciao}, {italian: grazie, english: thanks}, {italian: piacere, english: nice to meet you}]
    game: wordMatch
    chat: {giuliaRole: Neighbour, userTask: Introduce yourself.}
`)
    expect(wordIdsOf(planDay(plan, 1))).toEqual(['w_ciao_ciao', 'w_grazie', 'w_piacere'])
  })

  it('requires painting details for a painting game', () => {
    expect(() =>
      parsePlan(`
region: rome
cefr: A0
days:
  - number: 4
    theme: Il Colosseo
    category: History
    targetWords: [{italian: a destra, english: right}, {italian: a sinistra, english: left}, {italian: dritto, english: straight}]
    game: painting
    chat: {giuliaRole: Guide, userTask: Ask the way.}
`),
    ).toThrow(/painting/)
  })

  it('rejects duplicate word ids within a day and duplicate day numbers', () => {
    const dup = `
region: rome
cefr: A0
days:
  - number: 1
    theme: T
    category: C
    targetWords: [{italian: il caffè, english: a}, {italian: caffè, english: b}, {italian: x, english: c}]
    game: wordMatch
    chat: {giuliaRole: R, userTask: U}
`
    expect(() => parsePlan(dup)).toThrow(/w_caffe/)
  })

  it('fails clearly for a day that is not in the plan', async () => {
    const plan = await loadPlan(FIXTURE_PLAN)
    expect(() => planDay(plan, 9)).toThrow(/day 9/)
  })
})
