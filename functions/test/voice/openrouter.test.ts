import { describe, expect, it, vi } from 'vitest'
import { STT_MODEL, TTS_MODEL, TTS_VOICE, speak, transcribe } from '../../src/voice/openrouter.js'

const jsonResponse = (status: number, body: unknown) => ({
  ok: status >= 200 && status < 300,
  status,
  json: async () => body,
  arrayBuffer: async () => new ArrayBuffer(0),
})

describe('transcribe', () => {
  it('posts base64 audio to the OpenRouter transcription endpoint', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse(200, { text: ' Io sono andato. ', usage: { seconds: 2.5, cost: 0.0001 } }))
    const result = await transcribe({ audioBase64: 'QUJD', format: 'm4a', apiKey: 'k' }, fetchImpl)

    expect(result).toEqual({ text: 'Io sono andato.', seconds: 2.5, costUsd: 0.0001 })
    const [url, init] = fetchImpl.mock.calls[0] as unknown as [string, { method: string; headers: Record<string, string>; body: string }]
    expect(url).toBe('https://openrouter.ai/api/v1/audio/transcriptions')
    expect(init.method).toBe('POST')
    expect(init.headers.Authorization).toBe('Bearer k')
    const body = JSON.parse(init.body)
    expect(body.model).toBe(STT_MODEL)
    expect(body.input_audio).toEqual({ data: 'QUJD', format: 'm4a' })
    expect(body.temperature).toBe(0)
    expect(body.prompt).toMatch(/exactly as spoken/i)
  })

  it('throws on a non-200 response', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse(402, { error: { message: 'no credit' } }))
    await expect(transcribe({ audioBase64: 'QUJD', format: 'm4a', apiKey: 'k' }, fetchImpl)).rejects.toThrow(/402/)
  })

  it('throws when the text is missing', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse(200, {}))
    await expect(transcribe({ audioBase64: 'QUJD', format: 'm4a', apiKey: 'k' }, fetchImpl)).rejects.toThrow(/text/)
  })
})

describe('speak', () => {
  it('returns mp3 bytes and a character-based cost', async () => {
    const bytes = new Uint8Array([1, 2, 3]).buffer
    const fetchImpl = vi.fn(async () => ({ ...jsonResponse(200, null), arrayBuffer: async () => bytes }))
    const result = await speak({ text: 'Ciao!', apiKey: 'k' }, fetchImpl)

    expect([...result.audio]).toEqual([1, 2, 3])
    expect(result.costUsd).toBeCloseTo(5 * 0.000015)
    const [url, init] = fetchImpl.mock.calls[0] as unknown as [string, { body: string; headers: Record<string, string> }]
    expect(url).toBe('https://openrouter.ai/api/v1/audio/speech')
    expect(init.headers.Authorization).toBe('Bearer k')
    expect(JSON.parse(init.body)).toEqual({ model: TTS_MODEL, input: 'Ciao!', voice: TTS_VOICE, response_format: 'mp3' })
  })

  it('throws on a non-200 response', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse(500, { error: { message: 'boom' } }))
    await expect(speak({ text: 'Ciao', apiKey: 'k' }, fetchImpl)).rejects.toThrow(/500/)
  })

  it('rejects empty text without calling the API', async () => {
    const fetchImpl = vi.fn()
    await expect(speak({ text: '  ', apiKey: 'k' }, fetchImpl)).rejects.toThrow(/empty/)
    expect(fetchImpl).not.toHaveBeenCalled()
  })
})
