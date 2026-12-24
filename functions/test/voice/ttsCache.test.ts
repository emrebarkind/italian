import { beforeEach, describe, expect, it, vi } from 'vitest'
import { cachedSpeak, ttsCacheKey } from '../../src/voice/ttsCache.js'
import { TTS_MODEL, TTS_VOICE } from '../../src/voice/openrouter.js'
import { testDb } from '../support/emulator.js'

const db = testDb()
let speak: ReturnType<typeof vi.fn>

beforeEach(() => {
  speak = vi.fn(async (text: string) => ({ audio: new Uint8Array([1, 2, text.length]), costUsd: 0.001 }))
})

describe('cachedSpeak', () => {
  it('speaks once per text and voice, then serves the stored mp3 for free', async () => {
    const text = `Ciao! Cominciamo? ${Math.random()}`
    const first = await cachedSpeak({ db, speak }, text)
    const second = await cachedSpeak({ db, speak }, text)
    expect(speak).toHaveBeenCalledTimes(1)
    expect(first.costUsd).toBe(0.001)
    expect(second.costUsd).toBe(0)
    expect([...second.audio]).toEqual([...first.audio])
  })

  it('the key depends on model, voice and exact text', () => {
    expect(ttsCacheKey('Ciao')).not.toBe(ttsCacheKey('Ciao!'))
    expect(ttsCacheKey('Ciao')).toMatch(/^[0-9a-f]{40}$/)
    expect(ttsCacheKey('Ciao')).toBe(ttsCacheKey('Ciao', TTS_MODEL, TTS_VOICE))
  })

  it('does not store audio that is too big for a document', async () => {
    speak.mockResolvedValueOnce({ audio: new Uint8Array(800_000), costUsd: 0.01 })
    const text = `Long ${Math.random()}`
    await cachedSpeak({ db, speak }, text)
    await cachedSpeak({ db, speak }, text)
    expect(speak).toHaveBeenCalledTimes(2)
  })

  it('a cache failure still speaks', async () => {
    const broken = { doc: () => ({ get: async () => { throw new Error('down') }, set: async () => { throw new Error('down') } }) }
    const r = await cachedSpeak({ db: broken as any, speak }, 'Ciao')
    expect(r.costUsd).toBe(0.001)
  })
})
