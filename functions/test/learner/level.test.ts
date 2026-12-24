import { describe, expect, it } from 'vitest'
import { normalizeCefr } from '../../src/learner/level.js'

describe('normalizeCefr', () => {
  it.each([
    ['a0', 'A0'],
    [' b1 ', 'B1'],
    ['C2', 'C2'],
    [undefined, 'A0'],
    [7, 'A0'],
    ['x', 'A0'],
  ])('%o -> %s', (value, level) => {
    expect(normalizeCefr(value)).toBe(level)
  })
})
