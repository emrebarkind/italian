import { mkdtemp, readFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { CostMeter, appendRunLog, tokensUsd, ttsUsd } from '../cost'

describe('cost', () => {
  it('prices Sonnet 4.6 (current) at $3 / $15 per MTok', () => {
    expect(tokensUsd('claude-sonnet-4-6', { input_tokens: 1_000_000, output_tokens: 1_000_000 })).toBe(18)
  })

  it('prices the 5.6 targets per MTok', () => {
    expect(tokensUsd('claude-opus-5-6', { input_tokens: 1_000_000, output_tokens: 1_000_000 })).toBe(24)
    expect(tokensUsd('claude-sonnet-5-6', { input_tokens: 1_000_000, output_tokens: 1_000_000 })).toBe(12)
  })

  it('prices fallback iterations at the serving model rate', () => {
    const usd = tokensUsd('claude-opus-5-6', {
      input_tokens: 0,
      output_tokens: 0,
      iterations: [
        { type: 'message', model: 'claude-opus-5-6', input_tokens: 1_000_000, output_tokens: 0 },
        { type: 'fallback_message', model: 'claude-opus-5', input_tokens: 1_000_000, output_tokens: 0 },
      ],
    } as any)
    expect(usd).toBe(4 + 5)
  })

  it('prices TTS characters at a configurable rate', () => {
    expect(ttsUsd(2500, 0.08)).toBeCloseTo(0.2)
  })

  it('appends each run to runs/<date>.json', async () => {
    const dir = await mkdtemp(join(tmpdir(), 'runs-'))
    const at = new Date('2026-12-22T10:00:00Z')
    const m = new CostMeter()
    m.addTokens('draft', 'claude-opus-5-6', { input_tokens: 10, output_tokens: 20 })
    m.addTts('story-rome-2', 100, 0.08)
    await appendRunLog(dir, { command: 'generate', args: { day: 2 } }, m, at)
    await appendRunLog(dir, { command: 'narrate', args: { day: 2 } }, new CostMeter(), at)
    const runs = JSON.parse(await readFile(join(dir, '2026-12-22.json'), 'utf8'))
    expect(runs).toHaveLength(2)
    expect(runs[0]).toMatchObject({
      command: 'generate',
      at: '2026-12-22T10:00:00.000Z',
      llm: [{ label: 'draft', model: 'claude-opus-5-6', input_tokens: 10, output_tokens: 20 }],
      tts: [{ label: 'story-rome-2', characters: 100 }],
    })
    expect(runs[0].totalUsd).toBeCloseTo((10 * 4 + 20 * 20) / 1e6 + 0.008)
  })
})
