import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { GOLD_CATEGORIES, parseGold } from '../../eval/score.js'

const dir = join(import.meta.dirname, '../../eval/gold')
const files = readdirSync(dir).filter((f) => f.endsWith('.jsonl'))
const items = files.flatMap((f) => parseGold(readFileSync(join(dir, f), 'utf8')))

describe('gold eval set', () => {
  it('parses: every span and mustNotFlag phrase is in the learner words', () => {
    expect(files.length).toBeGreaterThan(0)
  })

  it('has unique ids', () => {
    const ids = items.map((i) => i.id)
    expect(ids.length - new Set(ids).size).toBe(0)
  })

  it('has 200-500 items, at least 8 per category, and a quarter with nothing to correct', () => {
    expect(items.length).toBeGreaterThanOrEqual(200)
    expect(items.length).toBeLessThanOrEqual(500)
    for (const c of GOLD_CATEGORIES) expect(items.filter((i) => i.category === c).length, c).toBeGreaterThanOrEqual(8)
    expect(items.filter((i) => i.errors.length === 0).length / items.length).toBeGreaterThanOrEqual(0.25)
  })
})
