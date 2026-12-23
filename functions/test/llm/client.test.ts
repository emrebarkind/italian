import { describe, expect, it, vi } from 'vitest'
import { summarize } from '../../src/chat/summarize.js'
import {
  createLlmClient,
  DEFAULT_AWS_REGION,
  llmProvider,
  llmProviderFromEnv,
  llmSecretNames,
  modelId,
} from '../../src/llm/client.js'
import { BEDROCK_LEGACY_API_VERSION } from '../../src/llm/models.js'

const AWS = { AWS_ACCESS_KEY_ID: 'AKIAFAKEFAKEFAKE', AWS_SECRET_ACCESS_KEY: 'fake-secret-do-not-log' }
const feedback = { score: 82, scoreReason: 'Good order!', savedPhrases: ['Un caffè', 'Per favore'] }

describe('llmProvider', () => {
  it('defaults to bedrock', () => {
    expect(llmProvider(undefined)).toBe('bedrock')
    expect(llmProvider('')).toBe('bedrock')
  })

  it('accepts bedrock and anthropic', () => {
    expect(llmProvider('bedrock')).toBe('bedrock')
    expect(llmProvider('anthropic')).toBe('anthropic')
    expect(llmProvider(' Anthropic ')).toBe('anthropic')
  })

  it('rejects anything else', () => {
    expect(() => llmProvider('openai')).toThrow(/LLM_PROVIDER/)
  })
})

describe('llmProviderFromEnv', () => {
  it('reads LLM_PROVIDER from the process env (the only source; set in functions/.env)', () => {
    expect(llmProviderFromEnv({})).toBe('bedrock')
    expect(llmProviderFromEnv({ LLM_PROVIDER: 'anthropic' })).toBe('anthropic')
  })

  it('binds and builds from the same value', () => {
    const env = { LLM_PROVIDER: 'anthropic' }
    const provider = llmProviderFromEnv(env)
    expect(llmSecretNames(provider)).toEqual(['ANTHROPIC_API_KEY'])
    const secret = vi.fn((_n: string) => 'sk-test')
    createLlmClient({ provider, awsRegion: DEFAULT_AWS_REGION, secret })
    expect(secret.mock.calls.map((c) => c[0])).toEqual(llmSecretNames(provider))
  })
})

describe('modelId', () => {
  it('adds the us.anthropic. inference-profile prefix on Bedrock', () => {
    expect(modelId('claude-sonnet-4-6', 'bedrock')).toBe('us.anthropic.claude-sonnet-4-6')
  })

  it('keeps the bare id on the Anthropic API', () => {
    expect(modelId('claude-sonnet-4-6', 'anthropic')).toBe('claude-sonnet-4-6')
  })

  it('never double-prefixes', () => {
    expect(modelId('us.anthropic.claude-sonnet-4-6', 'bedrock')).toBe('us.anthropic.claude-sonnet-4-6')
    expect(modelId('anthropic.claude-sonnet-4-6', 'bedrock')).toBe('us.anthropic.claude-sonnet-4-6')
    expect(modelId('global.anthropic.claude-sonnet-4-6', 'anthropic')).toBe('claude-sonnet-4-6')
  })
})

describe('llmSecretNames', () => {
  it('binds only the selected provider secrets', () => {
    expect(llmSecretNames('bedrock')).toEqual(['AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY'])
    expect(llmSecretNames('anthropic')).toEqual(['ANTHROPIC_API_KEY'])
  })
})

describe('createLlmClient', () => {
  it('on bedrock reads only the AWS secrets', () => {
    const secret = vi.fn((name: string) => (AWS as Record<string, string>)[name] ?? '')
    createLlmClient({ provider: 'bedrock', awsRegion: 'us-east-1', secret })
    expect(secret.mock.calls.map((c) => c[0]).sort()).toEqual(['AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY'])
  })

  it('on anthropic reads only the Anthropic key', () => {
    const secret = vi.fn((_name: string) => 'sk-test')
    createLlmClient({ provider: 'anthropic', awsRegion: DEFAULT_AWS_REGION, secret })
    expect(secret.mock.calls.map((c) => c[0])).toEqual(['ANTHROPIC_API_KEY'])
  })

  it('fails clearly, without echoing values, when a selected secret is missing', () => {
    const secret = (name: string) => (name === 'AWS_ACCESS_KEY_ID' ? AWS.AWS_ACCESS_KEY_ID : '')
    expect(() => createLlmClient({ provider: 'bedrock', awsRegion: 'us-east-1', secret })).toThrow(
      /AWS_SECRET_ACCESS_KEY/,
    )
    try {
      createLlmClient({ provider: 'bedrock', awsRegion: 'us-east-1', secret })
    } catch (e) {
      expect(String(e)).not.toContain(AWS.AWS_ACCESS_KEY_ID)
    }
  })

  it('summarize runs unchanged through the real Bedrock Runtime client (fake fetch)', async () => {
    const requests: { url: string; headers: Headers; body: any }[] = []
    const fetchImpl = async (url: any, init: any) => {
      requests.push({ url: String(url), headers: new Headers(init.headers), body: JSON.parse(init.body) })
      return new Response(
        JSON.stringify({
          id: 'msg_1',
          type: 'message',
          role: 'assistant',
          model: 'us.anthropic.claude-sonnet-4-6',
          content: [
            { type: 'text', text: JSON.stringify({ ...feedback, usedWordIds: ['w_caffe'], corrections: [], memories: [] }) },
          ],
          stop_reason: 'end_turn',
          stop_sequence: null,
          usage: { input_tokens: 10, output_tokens: 5 },
        }),
        { status: 200, headers: { 'content-type': 'application/json' } },
      )
    }
    const client = createLlmClient(
      { provider: 'bedrock', awsRegion: 'us-east-1', secret: (n) => (AWS as Record<string, string>)[n] ?? '' },
      { fetch: fetchImpl as any, maxRetries: 0 },
    )
    const r = await summarize(client, {
      transcript: [{ role: 'user', text: 'Un caffè' }],
      targetWords: [{ id: 'w_caffe', italian: 'il caffè', english: 'coffee' }],
    })
    expect(r.summary?.usedWordIds).toEqual(['w_caffe'])
    expect(r.usage).toEqual({ input_tokens: 10, output_tokens: 5 })
    expect(requests).toHaveLength(1)
    const [req] = requests
    expect(req.url).toBe('https://bedrock-runtime.us-east-1.amazonaws.com/model/us.anthropic.claude-sonnet-4-6/invoke')
    expect(req.body.model).toBeUndefined()
    expect(req.body.anthropic_version).toBe(BEDROCK_LEGACY_API_VERSION)
    expect(req.body.output_config.format.type).toBe('json_schema')
    expect(req.headers.get('authorization')).toMatch(/^AWS4-HMAC-SHA256 /)
    expect(req.headers.get('authorization')).not.toContain(AWS.AWS_SECRET_ACCESS_KEY)
    expect(req.headers.get('x-api-key')).toBeNull()
  })

  it('on anthropic sends the bare model id to the Anthropic API', async () => {
    const bodies: any[] = []
    const fetchImpl = async (url: any, init: any) => {
      bodies.push({ url: String(url), body: JSON.parse(init.body) })
      return new Response(
        JSON.stringify({
          id: 'msg_1',
          type: 'message',
          role: 'assistant',
          model: 'claude-sonnet-4-6',
          content: [{ type: 'text', text: 'hi' }],
          stop_reason: 'end_turn',
          stop_sequence: null,
          usage: { input_tokens: 1, output_tokens: 1 },
        }),
        { status: 200, headers: { 'content-type': 'application/json' } },
      )
    }
    const client = createLlmClient(
      { provider: 'anthropic', awsRegion: DEFAULT_AWS_REGION, secret: () => 'sk-test' },
      { fetch: fetchImpl as any, maxRetries: 0 },
    )
    await client.messages.create({
      model: 'claude-sonnet-4-6',
      max_tokens: 10,
      messages: [{ role: 'user', content: 'x' }],
    })
    expect(bodies[0].url).toBe('https://api.anthropic.com/v1/messages')
    expect(bodies[0].body.model).toBe('claude-sonnet-4-6')
  })

  it('on bedrock pins anthropic_version bedrock-2023-05-31 in the body for Sonnet 4.6 (below Claude 4.7)', async () => {
    const r = bedrockRecorder()
    await r.client.messages.create({ model: 'claude-sonnet-4-6', max_tokens: 10, messages: [{ role: 'user', content: 'x' }] })
    expect(r.requests[0].body.anthropic_version).toBe(BEDROCK_LEGACY_API_VERSION)
    expect(r.requests[0].headers.get('anthropic-version')).toBeNull()
  })

  it('on bedrock keeps the SDK default API version (2026-10-21) for Claude 4.7 and later', async () => {
    const r = bedrockRecorder()
    await r.client.messages.create({ model: 'claude-sonnet-5-6', max_tokens: 10, messages: [{ role: 'user', content: 'x' }] })
    expect(r.requests[0].url).toContain('/model/us.anthropic.claude-sonnet-5-6/invoke')
    expect(r.requests[0].body.anthropic_version).toBe('2026-10-21')
  })

  it('on anthropic sends the SDK API version header (the Claude API accepts it for every model)', async () => {
    const headers: Headers[] = []
    const client = createLlmClient(
      { provider: 'anthropic', awsRegion: DEFAULT_AWS_REGION, secret: () => 'sk-test' },
      {
        fetch: (async (_url: any, init: any) => {
          headers.push(new Headers(init.headers))
          return okResponse('hi')
        }) as any,
        maxRetries: 0,
      },
    )
    await client.messages.create({ model: 'claude-sonnet-4-6', max_tokens: 10, messages: [{ role: 'user', content: 'x' }] })
    expect(headers[0].get('anthropic-version')).toBe('2026-10-21')
  })

  it('if Bedrock rejects output_config.format, warns loudly and retries once without it; local validation still runs', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    const summary = JSON.stringify({ ...feedback, usedWordIds: ['w_caffe', 'w_unknown'], corrections: [], memories: [] })
    const r = bedrockRecorder([
      () => new Response(JSON.stringify({ message: 'output_config.format: Extra inputs are not permitted' }), { status: 400 }),
      () => okResponse(summary),
    ])
    const res = await summarize(r.client, {
      transcript: [{ role: 'user', text: 'Un caffè' }],
      targetWords: [{ id: 'w_caffe', italian: 'il caffè', english: 'coffee' }],
    })
    expect(r.requests).toHaveLength(2)
    expect(r.requests[0].body.output_config.format.type).toBe('json_schema')
    expect(r.requests[1].body.output_config).toEqual({ effort: 'low' })
    // The schema moves into the system prompt; parseSummary still drops unknown ids.
    expect(r.requests[1].body.system).toContain('"usedWordIds"')
    expect(res.summary?.usedWordIds).toEqual(['w_caffe'])
    expect(warn.mock.calls[0][0]).toMatch(/rejected output_config\.format.*claude-sonnet-4-6.*validated locally/s)
    warn.mockRestore()
  })

  it('other 400s are not retried', async () => {
    const r = bedrockRecorder([
      () => new Response(JSON.stringify({ message: 'messages: at least one message is required' }), { status: 400 }),
    ])
    await expect(
      r.client.messages.create({
        model: 'claude-sonnet-4-6',
        max_tokens: 10,
        output_config: { format: { type: 'json_schema', schema: { type: 'object' } } },
        messages: [{ role: 'user', content: 'x' }],
      }),
    ).rejects.toThrow(/at least one message/)
    expect(r.requests).toHaveLength(1)
  })
})

function okResponse(text: string, model = 'us.anthropic.claude-sonnet-4-6') {
  return new Response(
    JSON.stringify({
      id: 'msg_1',
      type: 'message',
      role: 'assistant',
      model,
      content: [{ type: 'text', text }],
      stop_reason: 'end_turn',
      stop_sequence: null,
      usage: { input_tokens: 10, output_tokens: 5 },
    }),
    { status: 200, headers: { 'content-type': 'application/json' } },
  )
}

/** The real Bedrock Runtime client over a fake fetch that records each request. */
function bedrockRecorder(replies: (() => Response)[] = []) {
  const requests: { url: string; headers: Headers; body: any }[] = []
  const fetchImpl = async (url: any, init: any) => {
    requests.push({ url: String(url), headers: new Headers(init.headers), body: JSON.parse(init.body) })
    const next = replies.shift()
    return next ? next() : okResponse('hi')
  }
  const client = createLlmClient(
    { provider: 'bedrock', awsRegion: 'us-east-1', secret: (n) => (AWS as Record<string, string>)[n] ?? '' },
    { fetch: fetchImpl as any, maxRetries: 0 },
  )
  return { client, requests }
}
