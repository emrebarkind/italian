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

const AWS = { AWS_ACCESS_KEY_ID: 'AKIAFAKEFAKEFAKE', AWS_SECRET_ACCESS_KEY: 'fake-secret-do-not-log' }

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
  it('adds the anthropic. prefix on Bedrock', () => {
    expect(modelId('claude-opus-5-5', 'bedrock')).toBe('anthropic.claude-opus-5-5')
    expect(modelId('claude-sonnet-5-5', 'bedrock')).toBe('anthropic.claude-sonnet-5-5')
  })

  it('keeps the bare id on the Anthropic API', () => {
    expect(modelId('claude-opus-5-5', 'anthropic')).toBe('claude-opus-5-5')
  })

  it('never double-prefixes', () => {
    expect(modelId('anthropic.claude-opus-5-5', 'bedrock')).toBe('anthropic.claude-opus-5-5')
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

  it('summarize runs unchanged through the real Bedrock Mantle client (fake fetch)', async () => {
    const requests: { url: string; headers: Headers; body: any }[] = []
    const fetchImpl = async (url: any, init: any) => {
      requests.push({ url: String(url), headers: new Headers(init.headers), body: JSON.parse(init.body) })
      return new Response(
        JSON.stringify({
          id: 'msg_1',
          type: 'message',
          role: 'assistant',
          model: 'anthropic.claude-opus-5-5',
          content: [
            { type: 'text', text: JSON.stringify({ usedWordIds: ['w_caffe'], corrections: [], memories: [] }) },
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
    expect(req.url).toBe('https://bedrock-mantle.us-east-1.api.aws/anthropic/v1/messages')
    expect(req.body.model).toBe('anthropic.claude-opus-5-5')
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
          model: 'claude-opus-5-5',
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
      model: 'claude-opus-5-5',
      max_tokens: 10,
      messages: [{ role: 'user', content: 'x' }],
    })
    expect(bodies[0].url).toBe('https://api.anthropic.com/v1/messages')
    expect(bodies[0].body.model).toBe('claude-opus-5-5')
  })
})
