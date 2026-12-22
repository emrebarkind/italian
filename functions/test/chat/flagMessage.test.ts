import { beforeEach, describe, expect, it } from 'vitest'
import { flagMessage } from '../../src/chat/flagMessage.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
const deps = { db, now: () => new Date('2026-12-22T10:00:00Z') }
let uid: string

beforeEach(async () => {
  uid = uniqueUid()
  await db.doc(`users/${uid}/chatSessions/s1`).set({ status: 'started', mode: 'daily', dayId: 'rome-2' })
})

describe('flagMessage', () => {
  it('stores a flag for editor review', async () => {
    const r = await flagMessage(deps, uid, {
      sessionId: 's1',
      messageIndex: 2,
      text: 'Il Colosseo è a Milano.',
      note: 'wrong fact',
    })
    const f = (await db.doc(`flags/${r.flagId}`).get()).data()!
    expect(f).toMatchObject({
      uid,
      sessionId: 's1',
      messageIndex: 2,
      text: 'Il Colosseo è a Milano.',
      note: 'wrong fact',
      status: 'open',
      dayId: 'rome-2',
    })
  })

  it('requires sign-in, valid input and an own session', async () => {
    await expect(flagMessage(deps, undefined, { sessionId: 's1', messageIndex: 0 })).rejects.toMatchObject({ code: 'unauthenticated' })
    await expect(flagMessage(deps, uid, { sessionId: 's1', messageIndex: -1 })).rejects.toMatchObject({ code: 'invalid-argument' })
    await expect(flagMessage(deps, uid, { sessionId: 's1', messageIndex: 0, note: 'x'.repeat(2001) })).rejects.toMatchObject({ code: 'invalid-argument' })
    await expect(flagMessage(deps, uniqueUid(), { sessionId: 's1', messageIndex: 0 })).rejects.toMatchObject({ code: 'not-found' })
  })
})
