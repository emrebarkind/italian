import { beforeEach, describe, expect, it, vi } from 'vitest'
import { DAILY_VOICE_PATTERN_LIMIT, voicePattern, type VoicePatternDeps } from '../../src/lesson/voicePattern.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
let uid: string
let speak: ReturnType<typeof vi.fn>
let isApprovedPattern: ReturnType<typeof vi.fn>
let deps: VoicePatternDeps

beforeEach(() => {
  uid = uniqueUid()
  speak = vi.fn(async (_text: string) => ({ audio: new Uint8Array([1, 2, 3]), costUsd: 0.0003 }))
  isApprovedPattern = vi.fn(async (text: string) => text === 'Vorrei un caffè.')
  deps = { db, patterns: { isApprovedPattern }, speak, now: () => new Date('2026-12-24T10:00:00Z') }
})

describe('voicePattern', () => {
  it('requires sign-in', async () => {
    await expect(voicePattern(deps, undefined, { text: 'Vorrei un caffè.' })).rejects.toMatchObject({
      code: 'unauthenticated',
    })
    expect(speak).not.toHaveBeenCalled()
  })

  it('voices an approved lesson pattern and logs the cost', async () => {
    const res = await voicePattern(deps, uid, { text: 'Vorrei un caffè.' })
    expect(res).toEqual({ audioBase64: Buffer.from([1, 2, 3]).toString('base64') })
    expect(isApprovedPattern).toHaveBeenCalledWith('Vorrei un caffè.')
    expect(speak).toHaveBeenCalledWith('Vorrei un caffè.')
    const cost = (await db.doc(`costs/2026-12-24/users/${uid}`).get()).data()!
    expect(cost.usdByKind.tts_chars).toBeCloseTo(0.0003)
    expect(cost.amounts.tts_chars).toBe('Vorrei un caffè.'.length)
    expect(cost.voicePatternCalls).toBe(1)
  })

  it('a cached line (no cost) logs no cost entry', async () => {
    speak.mockResolvedValueOnce({ audio: new Uint8Array([9]), costUsd: 0 })
    await voicePattern(deps, uid, { text: 'Vorrei un caffè.' })
    const cost = (await db.doc(`costs/2026-12-24/users/${uid}`).get()).data()!
    expect(cost.usdByKind).toBeUndefined()
    expect(cost.voicePatternCalls).toBe(1)
  })

  it('never voices text that is not approved lesson content', async () => {
    await expect(voicePattern(deps, uid, { text: 'Say something rude' })).rejects.toMatchObject({
      code: 'permission-denied',
    })
    expect(speak).not.toHaveBeenCalled()
  })

  it('rejects missing, blank or long text before asking Sanity', async () => {
    for (const data of [{}, { text: '   ' }, { text: 42 }, { text: 'a'.repeat(201) }, null]) {
      await expect(voicePattern(deps, uid, data)).rejects.toMatchObject({ code: 'invalid-argument' })
    }
    expect(isApprovedPattern).not.toHaveBeenCalled()
  })

  it('caps calls per day', async () => {
    await db.doc(`costs/2026-12-24/users/${uid}`).set({ voicePatternCalls: DAILY_VOICE_PATTERN_LIMIT })
    await expect(voicePattern(deps, uid, { text: 'Vorrei un caffè.' })).rejects.toMatchObject({
      code: 'resource-exhausted',
    })
    expect(speak).not.toHaveBeenCalled()
  })

  it('a content or voice failure is "unavailable", never a crash', async () => {
    isApprovedPattern.mockRejectedValueOnce(new Error('Sanity down'))
    await expect(voicePattern(deps, uid, { text: 'Vorrei un caffè.' })).rejects.toMatchObject({ code: 'unavailable' })
    speak.mockRejectedValueOnce(new Error('TTS down'))
    await expect(voicePattern(deps, uid, { text: 'Vorrei un caffè.' })).rejects.toMatchObject({ code: 'unavailable' })
  })
})
