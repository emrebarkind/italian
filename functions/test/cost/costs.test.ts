import { describe, expect, it, vi } from 'vitest'
import { DEFAULT_MODELS, TARGET_MODELS } from '../../src/llm/models.js'
import {
  CLAUDE_USD_PER_MTOK,
  anthropicUsd,
  costDate,
  voiceUsd,
} from '../../src/cost/constants.js'

describe('cost math', () => {
  it('prices Claude Sonnet 4.6 at $3 in / $15 out per MTok (the current model)', () => {
    expect(CLAUDE_USD_PER_MTOK['claude-sonnet-4-6']).toEqual({ input: 3, output: 15 })
    expect(anthropicUsd({ input_tokens: 1_000_000, output_tokens: 0 }, 'claude-sonnet-4-6')).toBeCloseTo(3)
    expect(anthropicUsd({ input_tokens: 2000, output_tokens: 500 }, 'claude-sonnet-4-6')).toBeCloseTo(
      0.006 + 0.0075,
      8,
    )
  })

  it('prices the 5.6 targets and Bedrock ids at the logical model rate', () => {
    expect(CLAUDE_USD_PER_MTOK['claude-sonnet-5-6']).toEqual({ input: 2, output: 10 })
    expect(CLAUDE_USD_PER_MTOK['claude-opus-5-6']).toEqual({ input: 4, output: 20 })
    expect(anthropicUsd({ input_tokens: 0, output_tokens: 1_000_000 }, 'us.anthropic.claude-sonnet-5-6')).toBeCloseTo(10)
  })

  it('an unpriced model is logged loudly and estimated at the highest rate, never $0', () => {
    const err = vi.spyOn(console, 'error').mockImplementation(() => {})
    expect(anthropicUsd({ input_tokens: 1_000_000, output_tokens: 1_000_000 }, 'claude-haiku-9')).toBeCloseTo(4 + 20)
    expect(err.mock.calls[0][0]).toMatch(/CLAUDE_USD_PER_MTOK/)
    err.mockRestore()
  })

  it('every default and target model has a price', () => {
    for (const m of [...Object.values(DEFAULT_MODELS), ...Object.values(TARGET_MODELS)]) {
      expect(CLAUDE_USD_PER_MTOK[m], m).toBeDefined()
    }
  })

  it('voice usd is minutes x rate plus the reported LLM price', () => {
    expect(voiceUsd({ durationSecs: 150, usdPerMin: 0.08 })).toBeCloseTo(0.2)
    expect(voiceUsd({ durationSecs: 60, usdPerMin: 0.08, llmPriceUsd: 0.013 })).toBeCloseTo(0.093)
    expect(voiceUsd({ durationSecs: 0, usdPerMin: 0.08 })).toBe(0)
  })

  it('cost date uses the user timezone, else UTC', () => {
    const t = new Date('2026-12-22T23:30:00Z')
    expect(costDate('Europe/Istanbul', t)).toBe('2026-12-23')
    expect(costDate('America/New_York', t)).toBe('2026-12-22')
    expect(costDate(undefined, t)).toBe('2026-12-22')
    expect(costDate('Not/AZone', t)).toBe('2026-12-22')
  })
})
