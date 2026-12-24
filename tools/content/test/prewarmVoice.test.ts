import { createHash } from 'node:crypto'
import { describe, expect, it, vi } from 'vitest'
import { OPENROUTER_TTS_MODEL, OPENROUTER_TTS_VOICE } from '../narrate'
import { patternTexts, prewarm, ttsCacheKey } from '../prewarmVoice'

describe('ttsCacheKey', () => {
  it('matches the functions cache key: sha1(model, voice, text)', () => {
    const expected = createHash('sha1').update(`${OPENROUTER_TTS_MODEL}\n${OPENROUTER_TTS_VOICE}\nPiacere!`).digest('hex')
    expect(ttsCacheKey('Piacere!')).toBe(expected)
  })
})

describe('patternTexts', () => {
  it('collects every pattern and variant once, exactly as written', () => {
    const days = [
      { patterns: [{ italian: 'Piacere!', variantItalian: 'Piacere, Marta!' }, { italian: 'Grazie mille!' }] },
      { patterns: [{ italian: 'Piacere!' }, { italian: '  ' }] },
      {},
    ]
    expect(patternTexts(days)).toEqual(['Piacere!', 'Piacere, Marta!', 'Grazie mille!'])
  })
})

describe('prewarm', () => {
  it('voices only what the cache does not have and writes it to ttsCache', async () => {
    const fetchImpl = vi.fn(async (url: string, init?: RequestInit) => {
      if (url.includes('/documents/ttsCache/') && (!init || init.method === 'GET')) {
        return new Response('{}', { status: url.includes(ttsCacheKey('Piacere!')) ? 200 : 404 })
      }
      if (url.includes('/audio/speech')) return new Response(new Uint8Array([1, 2, 3]), { status: 200 })
      return new Response('{}', { status: 200 })
    })
    const r = await prewarm(['Piacere!', 'Grazie mille!'], { project: 'p', googleToken: 'g', openRouterKey: 'k', fetchImpl: fetchImpl as never })
    expect(r).toEqual({ cached: 1, voiced: 1, chars: 'Grazie mille!'.length })
    const write = fetchImpl.mock.calls.find(([u, i]) => (i as RequestInit | undefined)?.method === 'PATCH')!
    expect(write[0]).toContain(`/documents/ttsCache/${ttsCacheKey('Grazie mille!')}`)
    const body = JSON.parse(String((write[1] as RequestInit).body))
    expect(body.fields.mp3.stringValue).toBe(Buffer.from([1, 2, 3]).toString('base64'))
    expect(body.fields.text.stringValue).toBe('Grazie mille!')
  })
})
