import { readdirSync } from 'node:fs'
import { basename, join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { loadCurriculum, unitLevel } from '../curriculum'
import { loadPlan, wordIdsOf } from '../plan'

const DIR = join(__dirname, '..', 'plans')
const files = readdirSync(DIR).filter((f) => f.endsWith('.yaml')).sort()

describe('plans/*.yaml', () => {
  it('has a plan for every city', () => {
    expect(files).toEqual(['florence.yaml', 'milan.yaml', 'naples.yaml', 'rome.yaml'])
  })

  for (const file of files) {
    it(`${file} parses, matches its filename and has days 1..7`, async () => {
      const plan = await loadPlan(join(DIR, file))
      expect(plan.region).toBe(basename(file, '.yaml'))
      expect(plan.days.map((d) => d.number).sort((a, b) => a - b)).toEqual([1, 2, 3, 4, 5, 6, 7])
      expect(plan.days.some((d) => d.game === 'painting')).toBe(true)
    })
  }

  it('every word id is unique across all plans', async () => {
    const owner = new Map<string, string>()
    const clashes: string[] = []
    for (const file of files) {
      const plan = await loadPlan(join(DIR, file))
      for (const day of plan.days) {
        for (const id of wordIdsOf(day)) {
          const where = `${plan.region} day ${day.number}`
          const first = owner.get(id)
          if (first) clashes.push(`${id}: ${first} and ${where}`)
          else owner.set(id, where)
        }
      }
    }
    expect(clashes).toEqual([])
  })

  it('no plan has a tourist task', async () => {
    const tourist = /ticket|platform|discount|metro|which exit|the way to|fitting room|seat is free/i
    for (const file of files) {
      const plan = await loadPlan(join(DIR, file))
      for (const d of plan.days) {
        expect(d.chat.userTask, `${file} day ${d.number}`).not.toMatch(tourist)
        expect(d.chat.giuliaRole, `${file} day ${d.number}`).not.toMatch(tourist)
      }
    }
  })

  it("each plan's cefr matches its unit in curriculum.yaml", async () => {
    const c = await loadCurriculum()
    for (const file of files) {
      const plan = await loadPlan(join(DIR, file))
      expect(plan.cefr, file).toBe(unitLevel(c, plan.region))
    }
  })
})
