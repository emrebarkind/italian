import { describe, expect, it, vi } from 'vitest'
import { createOpenRouterClaude, isCapacityError, openRouterModelId, withFallback } from '../../src/llm/client.js'
import type { MessagesClient } from '../../src/chat/summarize.js'

const client = (create: (...a: unknown[]) => unknown) => ({ messages: { create } }) as unknown as MessagesClient

describe('LLM fallback to OpenRouter', () => {
  it('maps logical ids to OpenRouter ids', () => {
    expect(openRouterModelId('claude-sonnet-4-6')).toBe('anthropic/claude-sonnet-4.6')
    expect(openRouterModelId('us.anthropic.claude-sonnet-5-6')).toBe('anthropic/claude-sonnet-5.6')
  })

  it('recognises capacity errors only', () => {
    expect(isCapacityError({ status: 429 })).toBe(true)
    expect(isCapacityError(new Error('ThrottlingException: Too many requests'))).toBe(true)
    expect(isCapacityError({ status: 529, message: 'overloaded' })).toBe(true)
    expect(isCapacityError({ status: 400, message: 'bad request' })).toBe(false)
  })

  it('uses the fallback on 429 and not on other errors', async () => {
    const fb = vi.fn(async () => 'from openrouter')
    const throttled = withFallback(client(async () => { throw Object.assign(new Error('429 Too many requests'), { status: 429 }) }), client(fb))
    expect(await throttled.messages.create({ model: 'claude-sonnet-4-6' } as never)).toBe('from openrouter')
    const broken = withFallback(client(async () => { throw Object.assign(new Error('bad'), { status: 400 }) }), client(fb))
    await expect(broken.messages.create({ model: 'claude-sonnet-4-6' } as never)).rejects.toThrow('bad')
    expect(fb).toHaveBeenCalledTimes(1)
  })

  it('without a fallback the primary is returned unchanged', () => {
    const p = client(async () => 'x')
    expect(withFallback(p, null)).toBe(p)
  })

  it('OpenRouter client sends a Bearer key and the OpenRouter model id to /api/v1/messages', async () => {
    const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) =>
      new Response(
        JSON.stringify({ id: 'm', type: 'message', role: 'assistant', model: 'anthropic/claude-sonnet-4.6', content: [{ type: 'text', text: 'ok' }], stop_reason: 'end_turn', usage: { input_tokens: 1, output_tokens: 1 } }),
        { status: 200, headers: { 'content-type': 'application/json' } },
      ),
    )
    const c = createOpenRouterClaude('or-key', { fetch: fetchImpl as unknown as typeof fetch, maxRetries: 0 })
    await c.messages.create({ model: 'claude-sonnet-4-6', max_tokens: 5, messages: [{ role: 'user', content: 'hi' }] })
    const [url, init] = fetchImpl.mock.calls[0]
    expect(String(url)).toBe('https://openrouter.ai/api/v1/messages')
    expect(new Headers(init.headers).get('authorization')).toBe('Bearer or-key')
    expect(JSON.parse(String(init.body)).model).toBe('anthropic/claude-sonnet-4.6')
  })
})
