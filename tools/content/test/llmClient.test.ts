import { describe, expect, it, vi } from 'vitest'
import { CostMeter, tokensUsd } from '../cost'
import { generateDay } from '../generate-day'
import { callStructured, FALLBACK_BETA, InvalidOutputError, RefusalError } from '../llm'
import { AnthropicBedrock } from '@anthropic-ai/bedrock-sdk'
import { DRAFT_MODEL } from '../generate-day'
import {
  BEDROCK_REFUSAL_FALLBACKS,
  createLlmClient,
  DEFAULT_AWS_REGION,
  llmProvider,
  logicalModel,
  modelId,
  providerClient,
} from '../llmClient'
import { BEDROCK_LEGACY_API_VERSION, modelVersion, TARGET_MODELS } from '../models'
import { REVIEW_MODEL } from '../review'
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
    expect(modelId('claude-sonnet-4-6', 'bedrock')).toBe('us.anthropic.claude-sonnet-4-6')
    expect(modelId('anthropic.claude-sonnet-4-6', 'bedrock')).toBe('us.anthropic.claude-sonnet-4-6')
    expect(modelId('claude-opus-5-6', 'bedrock')).toBe('us.anthropic.claude-opus-5-6')
    expect(modelId('claude-sonnet-5-6', 'bedrock')).toBe('us.anthropic.claude-sonnet-5-6')
    expect(modelId('claude-opus-5-6', 'anthropic')).toBe('claude-opus-5-6')
    expect(modelId('us.anthropic.claude-opus-5-6', 'bedrock')).toBe('us.anthropic.claude-opus-5-6')
  })

  it('turns provider ids back into logical ids (for pricing)', () => {
    expect(logicalModel('us.anthropic.claude-opus-4-8')).toBe('claude-opus-4-8')
    expect(logicalModel('claude-sonnet-5')).toBe('claude-sonnet-5')
    expect(logicalModel('global.anthropic.claude-sonnet-4-6')).toBe('claude-sonnet-4-6')
  })

  it('prices Bedrock ids at the logical model rate', () => {
    expect(tokensUsd('us.anthropic.claude-sonnet-4-6', { input_tokens: 1_000_000, output_tokens: 0 })).toBe(3)
    expect(tokensUsd('us.anthropic.claude-opus-5-6', { input_tokens: 1_000_000, output_tokens: 0 })).toBe(4)
  })

  it('has no Bedrock refusal fallback while only Sonnet 4.6 is callable (never a 5.x target)', () => {
    expect(BEDROCK_REFUSAL_FALLBACKS).toEqual({})
    for (const target of Object.values(BEDROCK_REFUSAL_FALLBACKS)) expect(modelVersion(target)).toBeLessThan(5)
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

const draftMsg = () => message(JSON.stringify(day2Draft()), { model: `us.anthropic.${DRAFT_MODEL}` } as any)
const reviewMsg = () => message(JSON.stringify(day2Review()), { model: `us.anthropic.${REVIEW_MODEL}` } as any)
const refusalMsg = (model: string, token: string | null) =>
  message('', {
    model,
    stop_reason: 'refusal',
    stop_details: {
      type: 'refusal',
      category: 'cyber',
      explanation: null,
      fallback_credit_token: token,
      fallback_has_prefill_claim: false,
    },
    usage: { input_tokens: 100, output_tokens: 0 },
  } as any)

describe('generateDay through the Bedrock Runtime client (fake fetch)', () => {
  it('sends US profile ids to Bedrock Runtime, SigV4-signed, without server-side fallbacks', async () => {
    const r = run('bedrock', [draftMsg(), reviewMsg()])
    await r.go()
    expect(r.urls).toEqual([
      `https://bedrock-runtime.${DEFAULT_AWS_REGION}.amazonaws.com/model/us.anthropic.${DRAFT_MODEL}/invoke-with-response-stream`,
      `https://bedrock-runtime.${DEFAULT_AWS_REGION}.amazonaws.com/model/us.anthropic.${REVIEW_MODEL}/invoke-with-response-stream`,
    ])
    expect(r.calls[0]).toMatchObject({ output_config: { effort: 'high', format: { type: 'json_schema' } } })
    expect(r.calls[1]).toMatchObject({ output_config: { effort: 'medium', format: { type: 'json_schema' } } })
    for (const call of r.calls) {
      expect(call).not.toHaveProperty('fallbacks')
      expect(call).not.toHaveProperty('thinking')
      expect(call.anthropic_beta ?? []).not.toContain(FALLBACK_BETA)
    }
    for (const h of r.headers) {
      expect(h['anthropic-beta'] ?? '').not.toContain(FALLBACK_BETA)
      expect(h.authorization).toMatch(/^AWS4-HMAC-SHA256 /)
      expect(h.authorization).not.toContain(AWS.AWS_SECRET_ACCESS_KEY)
    }
    // Cost is metered under the logical model ids at their rates.
    expect(r.meter.llm.map((c) => c.model)).toEqual([DRAFT_MODEL, REVIEW_MODEL])
    expect(r.store.commits).toHaveLength(1)
  })

  it('pins anthropic_version bedrock-2023-05-31 in the body for Sonnet 4.6 (Bedrock takes 2026-10-21 only from Claude 4.7)', async () => {
    const r = run('bedrock', [draftMsg(), reviewMsg()])
    await r.go()
    expect(DRAFT_MODEL).toBe('claude-sonnet-4-6')
    for (const call of r.calls) expect(call.anthropic_version).toBe(BEDROCK_LEGACY_API_VERSION)
    for (const h of r.headers) expect(h['anthropic-version']).toBeUndefined()
  })

  it('keeps the SDK API version (2026-10-21) for the 5.6 targets', async () => {
    const fake = fakeFetch([message('{}', { model: `us.anthropic.${TARGET_MODELS.draft}` } as any)])
    const client = createLlmClient(bedrockEnv(), { fetch: fake.fetchImpl as any, maxRetries: 0 })
    await client.beta.messages
      .stream({ model: TARGET_MODELS.draft, max_tokens: 10, messages: [{ role: 'user', content: 'x' }] })
      .finalMessage()
    expect(fake.urls[0]).toContain(`/model/us.anthropic.${TARGET_MODELS.draft}/`)
    expect(fake.calls[0].anthropic_version).toBe('2026-10-21')
  })

  it('a refusal stops clearly on Bedrock today (RefusalError, one call, nothing written)', async () => {
    const r = run('bedrock', [refusalMsg(`us.anthropic.${DRAFT_MODEL}`, 'tok_1')])
    const err = await r.go().catch((e) => e)
    expect(err).toBeInstanceOf(RefusalError)
    expect(err.message).toMatch(/no fallback model was available/)
    expect(r.calls).toHaveLength(1)
    expect(r.store.commits).toHaveLength(0)
  })

  it('a configured client-side fallback (for later) retries on that model with the credit token', async () => {
    const fake = fakeFetch([
      refusalMsg('us.anthropic.claude-opus-5-6', 'tok_1'),
      message(JSON.stringify({ ok: true }), { model: 'us.anthropic.claude-opus-4-8' } as any),
    ])
    const raw = new AnthropicBedrock({
      awsRegion: DEFAULT_AWS_REGION,
      awsAccessKey: AWS.AWS_ACCESS_KEY_ID,
      awsSecretKey: AWS.AWS_SECRET_ACCESS_KEY,
      apiKey: null,
      fetch: fake.fetchImpl as any,
      maxRetries: 0,
    })
    const client = providerClient(raw, 'bedrock', { 'claude-opus-5-6': 'claude-opus-4-8' })
    const value = await callStructured(client, new CostMeter(), {
      label: 'draft',
      model: 'claude-opus-5-6',
      effort: 'high',
      maxTokens: 100,
      system: 's',
      user: 'u',
      schema: { type: 'object' },
      parse: (t) => ({ ok: true, value: JSON.parse(t) }),
    })
    expect(value).toEqual({ ok: true })
    expect(fake.urls.map((url) => new URL(url).pathname.split('/')[2])).toEqual([
      'us.anthropic.claude-opus-5-6',
      'us.anthropic.claude-opus-4-8',
    ])
    expect(fake.calls[1].fallback_credit_token).toMatchObject({ token: 'tok_1' })
  })

  it('if Bedrock rejects output_config.format, warns loudly and retries once without it; local validation still runs', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    const r = run('bedrock', [
      { httpStatus: 400, body: { message: 'output_config.format: Extra inputs are not permitted' } },
      draftMsg(),
      reviewMsg(),
    ])
    await r.go()
    expect(r.calls).toHaveLength(3)
    expect(r.calls[0].output_config.format.type).toBe('json_schema')
    expect(r.calls[1].output_config).toEqual({ effort: 'high' })
    expect(r.calls[1].system).toContain('matches this JSON schema')
    expect(r.calls[1].anthropic_version).toBe(BEDROCK_LEGACY_API_VERSION)
    expect(warn.mock.calls[0][0]).toMatch(/rejected output_config\.format.*claude-sonnet-4-6.*validated locally/s)
    expect(r.store.commits).toHaveLength(1)
    warn.mockRestore()
  })

  it('a retried reply that fails local validation still fails (validation is never dropped)', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    const r = run('bedrock', [
      { httpStatus: 400, body: { message: 'output_config.format is not supported for this model' } },
      message('not json', { model: `us.anthropic.${DRAFT_MODEL}` } as any),
      { httpStatus: 400, body: { message: 'output_config.format is not supported for this model' } },
      message('still not json', { model: `us.anthropic.${DRAFT_MODEL}` } as any),
    ])
    await expect(r.go()).rejects.toBeInstanceOf(InvalidOutputError)
    expect(r.store.commits).toHaveLength(0)
    warn.mockRestore()
  })

  it('other 400s are not retried', async () => {
    const r = run('bedrock', [{ httpStatus: 400, body: { message: 'messages: at least one message is required' } }])
    await expect(r.go()).rejects.toThrow(/at least one message/)
    expect(r.calls).toHaveLength(1)
  })
})

describe('generateDay through the anthropic provider', () => {
  it('keeps bare ids; no server-side fallback for Sonnet 4.6; SDK API version header', async () => {
    const r = run('anthropic', [
      message(JSON.stringify(day2Draft())),
      message(JSON.stringify(day2Review()), { model: REVIEW_MODEL }),
    ])
    await r.go()
    expect(r.urls[0]).toBe('https://api.anthropic.com/v1/messages')
    expect(r.calls.map((c) => c.model)).toEqual([DRAFT_MODEL, REVIEW_MODEL])
    for (const c of r.calls) expect(c).not.toHaveProperty('fallbacks')
    for (const h of r.headers) {
      expect(h['anthropic-beta'] ?? '').not.toContain(FALLBACK_BETA)
      expect(h['anthropic-version']).toBe('2026-10-21')
    }
  })
})
