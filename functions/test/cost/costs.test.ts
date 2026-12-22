import { describe, expect, it } from 'vitest'
import {
  OPUS_INPUT_USD_PER_MTOK,
  OPUS_OUTPUT_USD_PER_MTOK,
  anthropicUsd,
  costDate,
  voiceUsd,
} from '../../src/cost/constants.js'

describe('cost math', () => {
  it('uses Claude Opus 5.5 rates ($4 in / $20 out per MTok)', () => {
    expect(OPUS_INPUT_USD_PER_MTOK).toBe(4)
    expect(OPUS_OUTPUT_USD_PER_MTOK).toBe(20)
    expect(anthropicUsd({ input_tokens: 1_000_000, output_tokens: 0 })).toBeCloseTo(4)
    expect(anthropicUsd({ input_tokens: 2000, output_tokens: 500 })).toBeCloseTo(0.008 + 0.01)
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
