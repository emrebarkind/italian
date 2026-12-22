import { describe, expect, it, vi } from 'vitest'
import { CostMeter, tokensUsd } from '../cost'
import { generateDay } from '../generate-day'
import { FALLBACK_BETA, RefusalError } from '../llm'
import {
  BEDROCK_REFUSAL_FALLBACKS,
  createLlmClient,
  DEFAULT_AWS_REGION,
  llmProvider,
  logicalModel,
  modelId,
} from '../llmClient'
import { loadPlan } from '../plan'
import { day2Draft, day2Review, FakeStore, fakeFetch, FIXTURE_PLAN, message, type Scripted } from './helpers'

const AWS = { AWS_ACCESS_KEY_ID: 'AKIAFAKEFAKEFAKE', AWS_SECRET_ACCESS_KEY: 'fake-secret-do-not-log' }
const bedrockEnv = (extra: Record<string, string> = {}) => {
  const vars: Record<string, string> = { LLM_PROVIDER: 'bedrock', ...AWS, ...extra }
  return vi.fn((name: string) => vars[name])
}

describe('llmProvider', () => {
  it('defaults to bedrock and accepts anthropic', () => {
    expect(llmProvider(undefined)).toBe('bedrock')
    expect(llmProvider('')).toBe('bedrock')
    expect(llmProvider('anthropic')).toBe('anthropic')
    expect(llmProvider('BEDROCK')).toBe('bedrock')
  })

  it('rejects unknown providers', () => {
    expect(() => llmProvider('vertex')).toThrow(/LLM_PROVIDER/)
  })
})

describe('modelId / logicalModel', () => {
  it('maps the draft and review models', () => {
    expect(modelId('claude-opus-5-5', 'bedrock')).toBe('anthropic.claude-opus-5-5')
    expect(modelId('claude-sonnet-5-5', 'bedrock')).toBe('anthropic.claude-sonnet-5-5')
    expect(modelId('claude-opus-5-5', 'anthropic')).toBe('claude-opus-5-5')
    expect(modelId('anthropic.claude-opus-5-5', 'bedrock')).toBe('anthropic.claude-opus-5-5')
  })

  it('turns provider ids back into logical ids (for pricing)', () => {
    expect(logicalModel('anthropic.claude-opus-4-8')).toBe('claude-opus-4-8')
    expect(logicalModel('claude-sonnet-5')).toBe('claude-sonnet-5')
  })

  it('prices Bedrock ids at the logical model rate', () => {
    expect(tokensUsd('anthropic.claude-opus-5-5', { input_tokens: 1_000_000, output_tokens: 0 })).toBe(4)
  })

  it('has a client-side refusal fallback for both models', () => {
    expect(BEDROCK_REFUSAL_FALLBACKS).toEqual({
      'claude-opus-5-5': 'claude-opus-4-8',
      'claude-sonnet-5-5': 'claude-sonnet-5',
    })
  })
})

describe('createLlmClient credentials', () => {
  it('bedrock needs only the AWS keys (never the Anthropic key)', () => {
    const env = bedrockEnv()
    createLlmClient(env)
    const read = env.mock.calls.map((c) => c[0])
    expect(read).toContain('AWS_ACCESS_KEY_ID')
    expect(read).toContain('AWS_SECRET_ACCESS_KEY')
    expect(read).not.toContain('ANTHROPIC_API_KEY')
  })

  it('bedrock without AWS keys fails with the name, not a value', () => {
    const env = (n: string) => ({ LLM_PROVIDER: 'bedrock', AWS_ACCESS_KEY_ID: AWS.AWS_ACCESS_KEY_ID })[n]
    expect(() => createLlmClient(env)).toThrow(/AWS_SECRET_ACCESS_KEY/)
    expect(() => createLlmClient(env)).not.toThrow(new RegExp(AWS.AWS_ACCESS_KEY_ID))
  })

  it('anthropic needs only ANTHROPIC_API_KEY', () => {
    const vars: Record<string, string> = { LLM_PROVIDER: 'anthropic', ANTHROPIC_API_KEY: 'sk-test' }
    const env = vi.fn((n: string) => vars[n])
    createLlmClient(env)
    const read = env.mock.calls.map((c) => c[0])
    expect(read).toContain('ANTHROPIC_API_KEY')
    expect(read).not.toContain('AWS_ACCESS_KEY_ID')
    expect(() => createLlmClient((n) => ({ LLM_PROVIDER: 'anthropic' })[n])).toThrow(/ANTHROPIC_API_KEY/)
  })
})

const plan = await loadPlan(FIXTURE_PLAN)

function run(provider: 'bedrock' | 'anthropic', queue: Scripted[]) {
  const fake = fakeFetch(queue)
  const env =
    provider === 'bedrock'
      ? bedrockEnv()
      : (n: string) => ({ LLM_PROVIDER: 'anthropic', ANTHROPIC_API_KEY: 'sk-test' })[n]
  const client = createLlmClient(env, { fetch: fake.fetchImpl as any, maxRetries: 0 })
  const meter = new CostMeter()
  const store = new FakeStore()
  const deps = {
    anthropic: client,
    store,
    meter,
    out: { log: () => {}, warn: () => {} },
    saveDraft: async () => 'x.json',
  }
  return { ...fake, meter, store, go: () => generateDay(deps, { plan, region: 'rome', dayNumber: 2 }) }
}

const draftMsg = () => message(JSON.stringify(day2Draft()), { model: 'anthropic.claude-opus-5-5' } as any)
const reviewMsg = () => message(JSON.stringify(day2Review()), { model: 'anthropic.claude-sonnet-5-5' } as any)

describe('generateDay through the Bedrock Mantle client (fake fetch)', () => {
  it('sends anthropic.-prefixed ids to bedrock-mantle, SigV4-signed, without server-side fallbacks', async () => {
    const r = run('bedrock', [draftMsg(), reviewMsg()])
    await r.go()
    expect(r.urls).toEqual([
      `https://bedrock-mantle.${DEFAULT_AWS_REGION}.api.aws/anthropic/v1/messages`,
      `https://bedrock-mantle.${DEFAULT_AWS_REGION}.api.aws/anthropic/v1/messages`,
    ])
    expect(r.calls.map((c) => c.model)).toEqual(['anthropic.claude-opus-5-5', 'anthropic.claude-sonnet-5-5'])
    expect(r.calls[0]).toMatchObject({
      stream: true,
      output_config: { effort: 'high', format: { type: 'json_schema' } },
    })
    expect(r.calls[1]).toMatchObject({ output_config: { effort: 'medium', format: { type: 'json_schema' } } })
    for (const c of r.calls) expect(c).not.toHaveProperty('fallbacks')
    for (const h of r.headers) {
      expect(h['anthropic-beta'] ?? '').not.toContain(FALLBACK_BETA)
      expect(h.authorization).toMatch(/^AWS4-HMAC-SHA256 /)
      expect(h.authorization).not.toContain(AWS.AWS_SECRET_ACCESS_KEY)
    }
    // Cost is metered under the logical model ids at their rates.
    expect(r.meter.llm.map((c) => c.model)).toEqual(['claude-opus-5-5', 'claude-sonnet-5-5'])
    expect(r.store.commits).toHaveLength(1)
  })

  it('on a refusal retries client-side on the fallback model with the credit token', async () => {
    const refusal = message('', {
      model: 'anthropic.claude-opus-5-5',
      stop_reason: 'refusal',
      stop_details: {
        type: 'refusal',
        category: 'cyber',
        explanation: null,
        fallback_credit_token: 'tok_1',
        fallback_has_prefill_claim: false,
      },
      usage: { input_tokens: 100, output_tokens: 0 },
    } as any)
    const fallback = message(JSON.stringify(day2Draft()), { model: 'anthropic.claude-opus-4-8' } as any)
    const r = run('bedrock', [refusal, fallback, reviewMsg()])
    await r.go()
    expect(r.calls.map((c) => c.model)).toEqual([
      'anthropic.claude-opus-5-5',
      'anthropic.claude-opus-4-8',
      'anthropic.claude-sonnet-5-5',
    ])
    expect(r.calls[1].fallback_credit_token).toMatchObject({ token: 'tok_1' })
    expect(r.headers[0]['anthropic-beta']).toContain('fallback-credit-')
    expect(r.store.commits).toHaveLength(1)
    expect(r.meter.totalUsd).toBeGreaterThan(0)
  })

  it('a refusal with no credit token stops clearly (RefusalError, nothing written)', async () => {
    const refusal = message('', {
      model: 'anthropic.claude-opus-5-5',
      stop_reason: 'refusal',
      stop_details: {
        type: 'refusal',
        category: 'cyber',
        explanation: null,
        fallback_credit_token: null,
        fallback_has_prefill_claim: false,
      },
    } as any)
    const r = run('bedrock', [refusal])
    await expect(r.go()).rejects.toBeInstanceOf(RefusalError)
    expect(r.calls).toHaveLength(1)
    expect(r.store.commits).toHaveLength(0)
  })
})

describe('generateDay through the anthropic provider', () => {
  it('keeps bare ids and the server-side fallback', async () => {
    const r = run('anthropic', [
      message(JSON.stringify(day2Draft())),
      message(JSON.stringify(day2Review()), { model: 'claude-sonnet-5-5' }),
    ])
    await r.go()
    expect(r.urls[0]).toBe('https://api.anthropic.com/v1/messages')
    expect(r.calls.map((c) => c.model)).toEqual(['claude-opus-5-5', 'claude-sonnet-5-5'])
    for (const c of r.calls) expect(c.fallbacks).toBe('default')
    for (const h of r.headers) expect(h['anthropic-beta']).toContain(FALLBACK_BETA)
  })
})
