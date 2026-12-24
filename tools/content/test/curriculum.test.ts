import { describe, expect, it } from 'vitest'
import { loadCurriculum, unitLevel } from '../curriculum'

describe('curriculum.yaml', () => {
  it('has levels A0, A1, A2, B1 in order', async () => {
    const c = await loadCurriculum()
    expect(c.levels.map((l) => l.cefr)).toEqual(['A0', 'A1', 'A2', 'B1'])
  })

  it('A0 has a unit, ids are unique, every unit has grammar', async () => {
    const c = await loadCurriculum()
    expect(c.levels[0].units.length).toBeGreaterThan(0)
    const ids = c.levels.flatMap((l) => l.units.map((u) => u.id))
    expect(new Set(ids).size).toBe(ids.length)
    for (const u of c.levels.flatMap((l) => l.units)) expect(u.grammar.length).toBeGreaterThan(0)
  })

  it('finds the level of a unit', async () => {
    const c = await loadCurriculum()
    expect(unitLevel(c, 'rome')).toBe('A0')
    expect(unitLevel(c, 'florence')).toBe('A1')
    expect(unitLevel(c, 'naples')).toBe('A2')
    expect(unitLevel(c, 'atlantis')).toBeUndefined()
  })

  it('has no travel or tourist tasks', async () => {
    const c = await loadCurriculum()
    expect(JSON.stringify(c)).not.toMatch(/ticket|platform|discount|metro|bargain|tourist|travel/i)
  })
})
