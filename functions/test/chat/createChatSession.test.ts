import { beforeEach, describe, expect, it, vi } from 'vitest'
import { HttpsError } from 'firebase-functions/v2/https'
import {
  createChatSession,
  type CreateChatSessionDeps,
} from '../../src/chat/createChatSession.js'
import type { ContentSource } from '../../src/chat/content.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
const now = new Date('2026-12-22T10:00:00Z')

const content: ContentSource = {
  dailyScenario: async (dayId) =>
    dayId === 'rome-2'
      ? {
          gattoRole: 'A barista at a coffee bar in Rome',
          userTask: 'Order an espresso and ask for the bill.',
          targetWords: [{ id: 'w_caffe', italian: 'il caffè', english: 'coffee' }],
          targetPhrases: ['Un caffè, per favore.'],
          cultureNotes: [{ title: 'Al banco', body: 'Coffee at the bar is cheaper.' }],
        }
      : null,
  word: async (id) => (id === 'w_grazie' ? { id, italian: 'grazie', english: 'thank you' } : null),
}

let uid: string
let deps: CreateChatSessionDeps
let tokenCalls: ReturnType<typeof vi.fn>

beforeEach(async () => {
  uid = uniqueUid()
  tokenCalls = vi.fn(async () => ({ token: 'lk-token', conversationId: 'conv_1' }))
  deps = {
    db,
    content,
    conversationToken: tokenCalls,
    freeChatMinutesPerDay: async () => 5,
    entitled: async () => false,
    now: () => now,
  }
  await db.doc(`users/${uid}`).set({
    name: 'Emre',
    measuredLevel: 'A0',
    interests: ['art'],
    timezone: 'Europe/Istanbul',
  })
})

async function useFreeMinutes(minutes: number) {
  await db.doc(`costs/2026-12-22/users/${uid}`).set({ freeChatMinutes: minutes })
}

describe('createChatSession', () => {
  it('caps entitled free chat at 30 minutes', async () => {
    deps.entitled = async () => true
    await useFreeMinutes(29)
    await createChatSession(deps, uid, {mode:'free'})
    await useFreeMinutes(30)
    await expect(createChatSession(deps, uid, {mode:'free'})).rejects.toMatchObject({code:'resource-exhausted'})
  })
  it('push_to_talk: needs no voice token and stores the rendered prompt and opener', async () => {
    const r = await createChatSession(deps, uid, { mode: 'daily', dayId: 'rome-2', transport: 'push_to_talk' })
    expect(tokenCalls).not.toHaveBeenCalled()
    expect(r.conversationToken).toBeNull()
    expect(r.firstMessage).toBe('Ciao Emre! Sono Gatto. Allora, cominciamo? Let\'s begin!')
    const s = (await db.doc(`users/${uid}/chatSessions/${r.sessionId}`).get()).data()!
    expect(s.transport).toBe('push_to_talk')
    expect(s.conversationId).toBeNull()
    expect(s.systemPrompt).toContain('A barista at a coffee bar in Rome')
    expect(s.systemPrompt).not.toMatch(/\{\{\w+\}\}/)
    expect(s.turns).toEqual([{ role: 'gatto', text: r.firstMessage }])
  })

  it('rejects an unknown transport', async () => {
    await expect(createChatSession(deps, uid, { mode: 'free', transport: 'carrier_pigeon' })).rejects.toMatchObject({
      code: 'invalid-argument',
    })
  })

  it('Director: reviews a weak earlier concept and stores the plan', async () => {
    await db.doc(`users/${uid}/concept_mastery/it.avere.present`).set({
      name: 'Avere',
      pKnown: 0.1,
      attempts: 2,
      correct: 0,
      errors: 2,
      stabilityDays: 1,
      due: new Date('2026-12-20T00:00:00Z'),
      recentErrorTags: ['avere_wrong_person'],
    })
    const r = await createChatSession(deps, uid, { mode: 'daily', dayId: 'rome-2', transport: 'push_to_talk' })
    expect(r.dynamicVariables.review_focus).toBe('- Avere (recent slips: avere_wrong_person)')
    expect(r.dynamicVariables.correction_style).toMatch(/^Balanced/)
    expect(r.dynamicVariables.win_condition).toBe('Order an espresso and ask for the bill.')
    const s = (await db.doc(`users/${uid}/chatSessions/${r.sessionId}`).get()).data()!
    expect(s.director.reviewConcepts.map((c: { id: string }) => c.id)).toEqual(['it.avere.present'])
    expect(s.systemPrompt).toContain('- Avere (recent slips: avere_wrong_person)')
  })

  it('requires sign-in', async () => {
    await expect(createChatSession(deps, undefined, { mode: 'free' })).rejects.toMatchObject({
      code: 'unauthenticated',
    })
  })

  it('rejects bad input', async () => {
    await expect(createChatSession(deps, uid, { mode: 'nope' })).rejects.toBeInstanceOf(HttpsError)
    await expect(createChatSession(deps, uid, { mode: 'daily' })).rejects.toMatchObject({
      code: 'invalid-argument',
    })
  })

  it('daily: creates a started session and returns token + dynamic variables', async () => {
    const r = await createChatSession(deps, uid, { mode: 'daily', dayId: 'rome-2' })
    expect(r.conversationToken).toBe('lk-token')
    expect(r.dynamicVariables.user_id).toBe(uid)
    expect(r.dynamicVariables.session_id).toBe(r.sessionId)
    expect(r.dynamicVariables.culture_notes).toContain('Coffee at the bar is cheaper.')
    const s = (await db.doc(`users/${uid}/chatSessions/${r.sessionId}`).get()).data()!
    expect(s.status).toBe('started')
    expect(r.maxCallSeconds).toBe(300)
    expect(s.maxCallSeconds).toBe(r.maxCallSeconds)
    expect(s.mode).toBe('daily')
    expect(s.userTask).toBe('Order an espresso and ask for the bill.')
    expect(s.dayId).toBe('rome-2')
    expect(s.conversationId).toBe('conv_1')
    expect(s.localDate).toBe('2026-12-22')
    expect(s.startedAt).toBeDefined()
    expect(s.targetWords).toEqual([{ id: 'w_caffe', italian: 'il caffè', english: 'coffee' }])
    expect(s.userSpoke).toBe(false)
  })

  it('uses only server entitlement and never exceeds the configured agent ceiling', async () => {
    const free = await createChatSession(deps, uid, { mode: 'free', entitled: true, maxCallSeconds: 999 })
    expect(free.maxCallSeconds).toBe(180)
    deps.entitled = async (id) => id === uid
    for (const ceiling of [240, 900]) {
      deps.maxCallSeconds = ceiling
      const result = await createChatSession(deps, uid, { mode: 'free' })
      expect(result.maxCallSeconds).toBe(Math.min(600, ceiling))
      const session = await db.doc(`users/${uid}/chatSessions/${result.sessionId}`).get()
      expect(session.get('maxCallSeconds')).toBe(result.maxCallSeconds)
    }
  })

  it('daily: unknown day is not-found', async () => {
    await expect(
      createChatSession(deps, uid, { mode: 'daily', dayId: 'rome-99' }),
    ).rejects.toMatchObject({ code: 'not-found' })
  })

  it('free: returns resource-exhausted once 5 minutes are used today', async () => {
    await useFreeMinutes(5)
    await expect(createChatSession(deps, uid, { mode: 'free' })).rejects.toMatchObject({
      code: 'resource-exhausted',
    })
    expect(tokenCalls).not.toHaveBeenCalled()
  })

  it('free: under the cap works, with the focus word as target', async () => {
    await useFreeMinutes(4.5)
    const r = await createChatSession(deps, uid, { mode: 'free', focusWordId: 'w_grazie' })
    expect(r.conversationToken).toBe('lk-token')
    expect(r.dynamicVariables.target_words).toBe('grazie (thank you)')
    const s = (await db.doc(`users/${uid}/chatSessions/${r.sessionId}`).get()).data()!
    expect(s.mode).toBe('free')
    expect(s.dayId).toBeNull()
  })

  it('daily: still returns a token when the free cap is used up', async () => {
    await useFreeMinutes(50)
    const r = await createChatSession(deps, uid, { mode: 'daily', dayId: 'rome-2' })
    expect(r.conversationToken).toBe('lk-token')
  })

  /** Simulates the webhook marking a session in which the learner spoke. */
  async function markSpoke(sessionId: string) {
    await db.doc(`users/${uid}/chatSessions/${sessionId}`).update({ userSpoke: true })
  }

  async function finishScene(dayId = 'rome-2', step = 'use') {
    await db.doc(`users/${uid}/days/${dayId}`).set({ doneSteps: ['game', 'story', step] }, { merge: true })
  }

  const daily = (dayId = 'rome-2', d = deps) =>
    createChatSession(d, uid, { mode: 'daily', dayId, transport: 'push_to_talk' })

  async function spokenSessions(count: number, dayId = 'rome-2') {
    for (let i = 0; i < count; i++) await markSpoke((await daily(dayId)).sessionId)
  }

  const refused = {
    code: 'resource-exhausted',
    message: "You've played this a lot today. Talk with Gatto, or come back tomorrow.",
  }

  // Istanbul is already on 2026-12-23 after 21:00Z.
  const tomorrow = () => ({ ...deps, now: () => new Date('2026-12-22T22:00:00Z') })

  it('daily: stores whether the session replays a played scene; free chat never does', async () => {
    const stored = async (id: string) => (await db.doc(`users/${uid}/chatSessions/${id}`).get()).get('replay')
    expect(await stored((await daily()).sessionId)).toBe(false)
    await finishScene()
    expect(await stored((await daily()).sessionId)).toBe(true)
    expect(await stored((await createChatSession(deps, uid, { mode: 'free' })).sessionId)).toBe(false)
  })

  it.each(['use', 'chat'])('daily replays: with "%s" done, the fourth spoken replay of the day is refused', async (step) => {
    await finishScene('rome-2', step)
    await spokenSessions(3)
    await expect(daily()).rejects.toMatchObject(refused)
    // Free chat (minutes-based) is still available.
    await expect(createChatSession(deps, uid, { mode: 'free' })).resolves.toBeTruthy()
    await expect(daily('rome-2', tomorrow())).resolves.toBeTruthy()
  })

  it('daily replays: the attempts that finished the scene do not count as replays', async () => {
    await spokenSessions(2)
    await finishScene()
    await spokenSessions(3)
    await expect(daily()).rejects.toMatchObject(refused)
  })

  it('daily replays: sessions where the learner never spoke do not count', async () => {
    await finishScene()
    for (let i = 0; i < 5; i++) await daily()
    await expect(daily()).resolves.toBeTruthy()
  })

  describe('across scenes', () => {
    beforeEach(async () => {
      const scenario = (await content.dailyScenario('rome-2'))!
      deps.content = { ...content, dailyScenario: async () => scenario }
      for (const dayId of ['rome-2', 'rome-3', 'rome-4']) await finishScene(dayId)
    })

    it('free account: three replays spread over two scenes use up the day', async () => {
      await spokenSessions(2, 'rome-2')
      await spokenSessions(1, 'rome-3')
      await expect(daily('rome-4')).rejects.toMatchObject(refused)
    })

    it('entitled: the limit is per scene', async () => {
      deps.entitled = async () => true
      await spokenSessions(2, 'rome-2')
      await spokenSessions(1, 'rome-3')
      await expect(daily('rome-4')).resolves.toBeTruthy()
      await spokenSessions(1, 'rome-2')
      await expect(daily('rome-2')).rejects.toMatchObject(refused)
    })
  })

  it('daily unplayed scene: the fourth spoken attempt of the day is refused', async () => {
    await spokenSessions(3)
    await expect(daily()).rejects.toMatchObject(refused)
    await expect(daily('rome-2', tomorrow())).resolves.toBeTruthy()
  })

  it('daily unplayed scene: attempts where the learner never spoke do not count', async () => {
    for (let i = 0; i < 5; i++) await daily()
    await expect(daily()).resolves.toBeTruthy()
  })

  describe('continuing a dropped scene', () => {
    const sessionRef = (id: string) => db.doc(`users/${uid}/chatSessions/${id}`)
    const stored = async (id: string) => (await sessionRef(id).get()).data()!

    const continueFrom = (continuesSessionId: unknown, d = deps, dayId = 'rome-2') =>
      createChatSession(d, uid, { mode: 'daily', dayId, transport: 'push_to_talk', continuesSessionId })

    /** Uses up the day's attempts; returns the last session, dropped after a learner line. */
    async function lastAttempt(): Promise<string> {
      await spokenSessions(2)
      const { sessionId } = await daily()
      await markSpoke(sessionId)
      return sessionId
    }

    it.each([
      ['an unplayed', false],
      ['a played', true],
    ])('%s scene: the last allowed attempt goes on after a drop', async (_, played) => {
      if (played) await finishScene()
      const dropped = await lastAttempt()
      await expect(daily()).rejects.toMatchObject(refused)
      const { sessionId } = await continueFrom(dropped)
      expect((await stored(sessionId)).replay).toBe(played)
      expect(sessionId).not.toBe(dropped)
    })

    it('keeps the replay value of the first session', async () => {
      const dropped = await lastAttempt()
      await finishScene()
      const { sessionId } = await continueFrom(dropped)
      expect((await stored(sessionId)).replay).toBe(false)
      // So today's replays are untouched.
      await spokenSessions(3)
      await expect(daily()).rejects.toMatchObject(refused)
    })

    it('two continuations per attempt, also in a chain; the third is a normal session', async () => {
      const dropped = await lastAttempt()
      const second = (await continueFrom(dropped)).sessionId
      await markSpoke(second)
      const third = (await continueFrom(second)).sessionId
      await markSpoke(third)
      for (const id of [dropped, second, third]) {
        await expect(continueFrom(id)).rejects.toMatchObject(refused)
      }
    })

    it('with attempts left, the third continuation opens and uses one', async () => {
      const { sessionId: dropped } = await daily()
      await markSpoke(dropped)
      for (let i = 0; i < 3; i++) await markSpoke((await continueFrom(dropped)).sessionId)
      // Two attempts so far: the talk with its two continuations, and the third.
      await markSpoke((await daily()).sessionId)
      await expect(daily()).rejects.toMatchObject(refused)
    })

    it('at once: only two of four calls get through', async () => {
      const dropped = await lastAttempt()
      const results = await Promise.allSettled(Array.from({ length: 4 }, () => continueFrom(dropped)))
      expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(2)
    })

    it('the whole conversation counts once', async () => {
      const { sessionId: dropped } = await daily()
      await markSpoke(dropped)
      const { sessionId } = await continueFrom(dropped)
      await markSpoke(sessionId)
      await spokenSessions(2)
      await expect(daily()).rejects.toMatchObject(refused)
    })

    it('gives no exemption for a session that does not qualify', async () => {
      const dropped = await lastAttempt()
      const copy = await stored(dropped)
      const other = uniqueUid()
      await db.doc(`users/${other}/chatSessions/theirs`).set(copy)
      const changed = async (id: string, fields: object) => {
        await sessionRef(id).set({ ...copy, userSpoke: false, ...fields })
        return id
      }
      const invalid = {
        "another user's": 'theirs',
        unknown: 'nosuchsession',
        unspoken: await changed('unspoken', {}),
        ended: await changed('ended', { status: 'ended', userSpoke: true, localDate: '2026-12-22', dayId: 'rome-2', replay: null }),
        "another scene's": await changed('scene', { userSpoke: true, dayId: 'rome-3' }),
        "yesterday's": await changed('yesterday', { userSpoke: true, localDate: '2026-12-21' }),
        'a free chat': await changed('free', { userSpoke: true, mode: 'free', dayId: null }),
        'a path': `${dropped}/x`,
        reserved: '__x__',
        empty: '',
        'a number': 7,
        null: null,
      }
      for (const [name, id] of Object.entries(invalid)) {
        await expect(continueFrom(id), name).rejects.toMatchObject(refused)
      }
      await expect(continueFrom(dropped)).resolves.toBeTruthy()
    })

    it('an invalid id with attempts left opens a normal session', async () => {
      for (const id of ['nosuchsession', '__x__', 7]) {
        await markSpoke((await continueFrom(id)).sessionId)
      }
      await expect(daily()).rejects.toMatchObject(refused)
    })

    it('a failure to open the scene does not use up a continuation', async () => {
      const dropped = await lastAttempt()
      const down = { ...deps, content: { ...content, dailyScenario: async () => Promise.reject(new Error('offline')) } }
      for (let i = 0; i < 2; i++) await expect(continueFrom(dropped, down)).rejects.toThrow('offline')
      await expect(continueFrom(dropped)).resolves.toBeTruthy()
    })

    it('free chat ignores it: the minute limit is unchanged', async () => {
      const { sessionId } = await createChatSession(deps, uid, { mode: 'free', transport: 'push_to_talk' })
      await markSpoke(sessionId)
      await useFreeMinutes(5)
      await expect(
        createChatSession(deps, uid, { mode: 'free', transport: 'push_to_talk', continuesSessionId: sessionId }),
      ).rejects.toMatchObject({ code: 'resource-exhausted' })
    })
  })

  it('reads the app spelling of the level: a0 still gets the beginner rules', async () => {
    await db.doc(`users/${uid}`).update({ measuredLevel: 'a0' })
    const concepts = [{ id: 'it.essere.present', name: 'Essere', ruleEn: 'Sono, sei, è.' }]
    const scenario = (await content.dailyScenario('rome-2'))!
    deps.content = { ...content, dailyScenario: async () => ({ ...scenario, concepts }) }
    await db.doc(`users/${uid}/concept_mastery/it.essere.present`).set({ pKnown: 0.9 })
    const r = await daily()
    const s = (await db.doc(`users/${uid}/chatSessions/${r.sessionId}`).get()).data()!
    expect(s.cefr).toBe('A0')
    expect(s.director.correctionStyle).toBe('balanced')
    expect(r.dynamicVariables.cefr).toBe('A0')
  })

  it('fails closed when the token has no conversation id', async () => {
    const noId = { ...deps, conversationToken: async () => ({ token: 'lk-token' }) }
    await expect(createChatSession(noId, uid, { mode: 'free' })).rejects.toMatchObject({
      code: 'unavailable', message: 'Gatto is not reachable right now.',
    })
    expect((await db.collection(`users/${uid}/chatSessions`).get()).size).toBe(0)
  })

  it('uses the user timezone for "today"', async () => {
    // 2026-12-22T23:30Z is already 2026-12-23 in Istanbul: yesterday's usage
    // does not count.
    await useFreeMinutes(5)
    const late = { ...deps, now: () => new Date('2026-12-22T23:30:00Z') }
    const r = await createChatSession(late, uid, { mode: 'free' })
    expect(r.sessionId).toBeTruthy()
  })

  it('passes the latest memories to Gatto', async () => {
    await db.collection(`users/${uid}/memories`).add({
      fact: 'Has a dog called Pippo',
      createdAt: new Date('2026-12-01T00:00:00Z'),
      sourceSessionId: 'old',
    })
    const r = await createChatSession(deps, uid, { mode: 'free' })
    expect(r.dynamicVariables.memories).toBe('- Has a dog called Pippo')
  })

  it('passes the learning goal and up to 5 recent mistakes, newest first', async () => {
    await db.doc(`users/${uid}`).update({ goal: 'work' })
    for (let i = 0; i < 4; i++) {
      await db.collection(`users/${uid}/chatSessions`).doc(`old${i}`).set({
        status: 'ended',
        startedAt: new Date(Date.UTC(2026, 11, 10 + i)),
        summary: { corrections: [
          { said: `a${i}`, better: `b${i}` },
          { said: `c${i}`, better: `d${i}` },
        ] },
      })
    }
    const r = await createChatSession(deps, uid, { mode: 'free' })
    expect(r.dynamicVariables.learning_goal).toBe('Work')
    const lines = r.dynamicVariables.recent_mistakes.split('\n')
    expect(lines).toHaveLength(5)
    expect(lines[0]).toBe('- "a3" -> "b3"')
  })
})
