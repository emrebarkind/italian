import { describe, expect, it, vi } from 'vitest'
import { assessPronunciation, parsePronunciation, warmUp } from '../../src/voice/pronunciation.js'

const url = 'https://openpronounce-xyz.a.run.app'

describe('assessPronunciation', () => {
  it('posts the audio and the transcript as the expected text, with an ID token', async () => {
    const fetchImpl = vi.fn(async (u: string, _init?: RequestInit) =>
      u.startsWith('http://metadata')
        ? new Response('id-token')
        : new Response(
            JSON.stringify({
              score: 71.2,
              scores: { total: 71.2, accuracy: 70, fluency: 80, prosodic: 60 },
              reliable: true,
              reasons: [],
              differences: { errors: [{ word: 'caffè', expected: 'kaffɛ', actual: 'kafe', confidence: 0.8 }] },
            }),
          ),
    )
    const r = await assessPronunciation({ url, audioBase64: 'QUJD', format: 'm4a', text: 'Un caffè' }, fetchImpl as never)
    expect(r).toEqual({
      score: 71.2,
      scores: { total: 71.2, accuracy: 70, fluency: 80, prosodic: 60 },
      reliable: true,
      mispronounced: [{ word: 'caffè', expected: 'kaffɛ', heard: 'kafe', confidence: 0.8 }],
    })
    const [tokenUrl, tokenInit] = fetchImpl.mock.calls[0]
    expect(tokenUrl).toContain(`audience=${encodeURIComponent(url)}`)
    expect(new Headers(tokenInit!.headers).get('Metadata-Flavor')).toBe('Google')
    const [postUrl, postInit] = fetchImpl.mock.calls[1]
    expect(postUrl).toBe(`${url}/pronunciation`)
    expect(new Headers(postInit!.headers).get('Authorization')).toBe('Bearer id-token')
    const form = postInit!.body as FormData
    expect(form.get('expected_text')).toBe('Un caffè')
    expect(form.get('lang')).toBe('it')
    expect((form.get('file') as File).name).toBe('turn.m4a')
  })

  it('returns null on errors or timeouts instead of throwing', async () => {
    const failing = vi.fn(async () => new Response('down', { status: 503 }))
    expect(await assessPronunciation({ url, audioBase64: 'QUJD', format: 'm4a', text: 'x' }, failing as never)).toBeNull()
    const slow = vi.fn((_u: string, init?: RequestInit) =>
      new Promise<Response>((_, reject) => init?.signal?.addEventListener('abort', () => reject(new Error('aborted')))),
    )
    expect(
      await assessPronunciation({ url, audioBase64: 'QUJD', format: 'm4a', text: 'x', timeoutMs: 20 }, slow as never),
    ).toBeNull()
  })

  it('parse drops malformed results', () => {
    expect(parsePronunciation({ score: 'x' })).toBeNull()
    expect(parsePronunciation({ score: 50, reliable: false })).toEqual({ score: 50, scores: null, reliable: false, mispronounced: [] })
  })

  it('silentWav is a valid 16 kHz mono WAV', async () => {
    const { silentWav } = await import('../../src/voice/pronunciation.js')
    const w = silentWav(0.5)
    expect(w.toString('ascii', 0, 4)).toBe('RIFF')
    expect(w.readUInt32LE(24)).toBe(16000)
    expect(w.length).toBe(44 + 16000)
  })

  it('warmUp never throws', async () => {
    const f = vi.fn(async () => {
      throw new Error('cold')
    })
    await expect(warmUp(url, f as never)).resolves.toBeUndefined()
  })
})
