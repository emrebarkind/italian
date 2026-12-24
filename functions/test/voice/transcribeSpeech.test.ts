import { beforeEach, describe, expect, it, vi } from 'vitest'
import { DAILY_TRANSCRIBE_LIMIT, transcribeSpeech, type TranscribeSpeechDeps } from '../../src/voice/transcribeSpeech.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
let uid: string
let transcribe: ReturnType<typeof vi.fn>
let deps: TranscribeSpeechDeps

beforeEach(() => {
  uid = uniqueUid()
  transcribe = vi.fn(async () => ({ text: ' Mi chiamo Emre. ', seconds: 2, costUsd: 0.0002 }))
  deps = { db, transcribe, now: () => new Date('2026-12-24T10:00:00Z') }
})

describe('transcribeSpeech', () => {
  it('requires sign-in', async () => {
    await expect(transcribeSpeech(deps, undefined, { audioBase64: 'QUJD', format: 'm4a' })).rejects.toMatchObject({
      code: 'unauthenticated',
    })
  })

  it('returns the verbatim text and logs the cost', async () => {
    expect(await transcribeSpeech(deps, uid, { audioBase64: 'QUJD', format: 'm4a' })).toEqual({ text: 'Mi chiamo Emre.' })
    expect(transcribe).toHaveBeenCalledWith('QUJD', 'm4a')
    const cost = (await db.doc(`costs/2026-12-24/users/${uid}`).get()).data()!
    expect(cost.usdByKind.stt_seconds).toBeCloseTo(0.0002)
    expect(cost.transcribeCalls).toBe(1)
  })

  it('rejects bad or long audio', async () => {
    await expect(transcribeSpeech(deps, uid, { audioBase64: 'QUJD', format: 'exe' })).rejects.toMatchObject({
      code: 'invalid-argument',
    })
    await expect(
      transcribeSpeech(deps, uid, { audioBase64: 'A'.repeat(700_001), format: 'm4a' }),
    ).rejects.toMatchObject({ code: 'invalid-argument' })
  })

  it('caps calls per day', async () => {
    await db.doc(`costs/2026-12-24/users/${uid}`).set({ transcribeCalls: DAILY_TRANSCRIBE_LIMIT })
    await expect(transcribeSpeech(deps, uid, { audioBase64: 'QUJD', format: 'm4a' })).rejects.toMatchObject({
      code: 'resource-exhausted',
    })
    expect(transcribe).not.toHaveBeenCalled()
  })
})
