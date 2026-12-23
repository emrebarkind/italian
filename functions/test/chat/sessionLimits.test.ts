import { describe, expect, it } from 'vitest'
import { maxCallSecondsFor } from '../../src/chat/sessionLimits.js'

describe('maxCallSecondsFor', () => {
  it('limits free chat to three minutes and daily scenes to five', () => {
    expect(maxCallSecondsFor('free', false)).toBe(180)
    expect(maxCallSecondsFor('daily', false)).toBe(300)
  })

  it('allows ten minutes in either mode with entitlement', () => {
    expect(maxCallSecondsFor('free', true)).toBe(600)
    expect(maxCallSecondsFor('daily', true)).toBe(600)
  })
})
