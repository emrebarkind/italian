import { createHmac } from 'node:crypto'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { handlePostCall, patternCardId, type PostCallDeps } from '../../src/chat/postCallWebhook.js'
import type { MessagesClient } from '../../src/chat/summarize.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
const secret = 'whsec_test'
const now = new Date('2026-12-22T10:05:00Z')

let uid: string
let sessionId: string
let create: ReturnType<typeof vi.fn>
let deps: PostCallDeps
let summaryReply: Record<string, unknown> | 'refusal'

function payload(transcript: { role: string; message: string | null }[], extra: Record<string, unknown> = {}) {
  return JSON.stringify({
    type: 'post_call_transcription',
    event_timestamp: Math.floor(now.getTime() / 1000),
    data: {
      agent_id: 'agent_gatto',
      conversation_id: 'conv_1',
      status: 'done',
      transcript: transcript.map((t) => ({ ...t, time_in_call_secs: 0 })),
      metadata: {
        start_time_unix_secs: Math.floor(now.getTime() / 1000) - 150,
        call_duration_secs: 150,
        cost: 296,
        charging: { llm_price: 0.02 },
      },
      conversation_initiation_client_data: {
        dynamic_variables: { user_id: uid, session_id: sessionId, user_name: 'Emre' },
      },
      ...extra,
    },
  })
}

function signed(body: string, ts = Math.floor(now.getTime() / 1000)) {
  const sig = createHmac('sha256', secret).update(`${ts}.${body}`).digest('hex')
  return { method: 'POST', rawBody: body, signature: `t=${ts},v0=${sig}` }
}

const talk = [
  { role: 'agent', message: 'Buongiorno! Cosa prendi?' },
  { role: 'user', message: 'Un caffè per favore. E la conta.' },
  { role: 'agent', message: null },
]

const costDoc = async () =>
  (await db.doc(`costs/2026-12-22/users/${uid}`).get()).data() ?? {}

beforeEach(async () => {
  uid = uniqueUid()
  sessionId = `s-${uid}`
  summaryReply = {
    score: 78,
    scoreReason: 'You ordered clearly!',
    savedPhrases: ['Un caffè', 'Il conto'],
    usedWordIds: ['w_caffe'],
    corrections: [{ said: 'la conta', better: 'il conto', wordId: 'w_conto' }],
    memories: ['Drinks espresso every morning'],
    errors: [{ span: 'la conta', type: 'vocabulary', tag: 'wrong_noun', severity: 'medium', confidence: 0.9 }],
    primaryError: {
      span: 'la conta',
      corrected: 'il conto',
      didYouMean: 'Vorrei il conto?',
      reasonEn: 'The bill is "il conto".',
    },
  }
  create = vi.fn(async () =>
    summaryReply === 'refusal'
      ? { content: [], stop_reason: 'refusal', usage: { input_tokens: 100, output_tokens: 0 } }
      : {
          content: [{ type: 'text', text: JSON.stringify(summaryReply) }],
          stop_reason: 'end_turn',
          usage: { input_tokens: 2000, output_tokens: 500 },
        },
  )
  deps = {
    db,
    webhookSecret: secret,
    anthropic: { messages: { create } } as unknown as MessagesClient,
    voiceUsdPerMin: 0.08,
    now: () => now,
  }
  await db.doc(`users/${uid}`).set({ name: 'Emre', timezone: 'UTC' })
  await db.doc(`users/${uid}/chatSessions/${sessionId}`).set({
    status: 'started',
    mode: 'daily',
    dayId: 'rome-2',
    userTask: 'Order an espresso and ask for the bill.',
    conversationId: 'conv_1',
    startedAt: new Date('2026-12-22T10:00:00Z'),
    targetWords: [
      { id: 'w_caffe', italian: 'il caffè', english: 'coffee' },
      { id: 'w_conto', italian: 'il conto', english: 'the bill' },
    ],
  })
})

describe('postCallWebhook', () => {
  it('scores completion against the approved task from the session', async () => {
    await handlePostCall(deps, signed(payload(talk)))
    expect(create).toHaveBeenCalledWith(expect.objectContaining({
      messages: [expect.objectContaining({ content: expect.stringContaining('Order an espresso and ask for the bill.') })],
    }))
  })

  it('rejects an unsigned webhook with 401', async () => {
    const r = await handlePostCall(deps, { method: 'POST', rawBody: payload(talk), signature: undefined })
    expect(r.status).toBe(401)
    expect(create).not.toHaveBeenCalled()
  })

  it('rejects a bad or stale signature with 401', async () => {
    const body = payload(talk)
    // Flip the first hex digit; always replacing it with '0' was a no-op 1 time in 16.
    const bad = {
      ...signed(body),
      signature: signed(body).signature.replace(/v0=(.)/, (_m, c: string) => `v0=${c === '0' ? '1' : '0'}`),
    }
    expect((await handlePostCall(deps, bad)).status).toBe(401)
    const stale = signed(body, Math.floor(now.getTime() / 1000) - 31 * 60)
    expect((await handlePostCall(deps, stale)).status).toBe(401)
  })

  it('ignores (200) an unknown session or mismatched conversation, and logs it', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => {})
    sessionId = 'does-not-exist'
    const unknown = await handlePostCall(deps, signed(payload(talk)))
    expect(unknown).toEqual({ status: 200, body: { ignored: true } })
    sessionId = `s-${uid}`
    const other = payload(talk, { conversation_id: 'conv_other' })
    expect(await handlePostCall(deps, signed(other))).toEqual({ status: 200, body: { ignored: true } })
    expect(create).not.toHaveBeenCalled()
    expect(warn).toHaveBeenCalledTimes(2)
    // The real session is untouched.
    expect((await db.doc(`users/${uid}/chatSessions/${sessionId}`).get()).get('status')).toBe('started')
    warn.mockRestore()
  })

  it('marks whether the learner spoke', async () => {
    await handlePostCall(deps, signed(payload(talk)))
    expect((await db.doc(`users/${uid}/chatSessions/${sessionId}`).get()).get('userSpoke')).toBe(true)
  })

  it('marks a silent session as userSpoke false', async () => {
    await handlePostCall(deps, signed(payload([{ role: 'agent', message: 'Ciao! Ci sei?' }])))
    expect((await db.doc(`users/${uid}/chatSessions/${sessionId}`).get()).get('userSpoke')).toBe(false)
  })

  it('post-call handles empty transcript', async () => {
    const r = await handlePostCall(
      deps,
      signed(payload([{ role: 'agent', message: 'Ciao! Ci sei?' }, { role: 'user', message: '  ' }])),
    )
    expect(r.status).toBe(200)
    expect(create).not.toHaveBeenCalled()
    const s = (await db.doc(`users/${uid}/chatSessions/${sessionId}`).get()).data()!
    expect(s.status).toBe('empty')
    expect(s.summary).toBeNull()
    const c = await costDoc()
    expect(c.usd).toBeCloseTo(150 / 60 * 0.08 + 0.02)
    expect(c.amounts.voice_minutes).toBeCloseTo(2.5)
  })

  it('summarizes, adds the corrected word as a chat card, stores memories and costs', async () => {
    const r = await handlePostCall(deps, signed(payload(talk)))
    expect(r.status).toBe(200)
    expect(create).toHaveBeenCalledTimes(1)

    const s = (await db.doc(`users/${uid}/chatSessions/${sessionId}`).get()).data()!
    expect(s.status).toBe('ended')
    expect(s.durationSecs).toBe(150)
    expect(s.transcript[0]).toEqual({ role: 'gatto', text: 'Buongiorno! Cosa prendi?' })
    expect(s.summary).toMatchObject({
      score: 78, scoreReason: 'You ordered clearly!', savedPhrases: ['Un caffè', 'Il conto'],
    })
    expect(s.summary.usedWordIds).toEqual(['w_caffe'])
    expect(s.summary.usedWords).toEqual([{ id: 'w_caffe', italian: 'il caffè', english: 'coffee' }])
    expect(s.summary.corrections).toEqual([{ said: 'la conta', better: 'il conto', wordId: 'w_conto' }])
    expect(s.summary).not.toHaveProperty('memories')
    expect(s.summary.errors).toEqual([
      { span: 'la conta', type: 'vocabulary', tag: 'wrong_noun', severity: 'medium', confidence: 0.9 },
    ])
    expect(s.summary.primaryError).toEqual({
      span: 'la conta',
      corrected: 'il conto',
      didYouMean: 'Vorrei il conto?',
      reasonEn: 'The bill is "il conto".',
    })

    const card = (await db.doc(`users/${uid}/cards/w_conto`).get()).data()!
    expect(card).toMatchObject({ cardId: 'w_conto', source: 'chat', ease: 2.5, intervalDays: 0, repetitions: 0 })

    const mems = await db.collection(`users/${uid}/memories`).get()
    expect(mems.docs.map((d) => d.data().fact)).toEqual(['Drinks espresso every morning'])
    expect(mems.docs[0].data().sourceSessionId).toBe(sessionId)

    const c = await costDoc()
    const voice = 2.5 * 0.08 + 0.02
    const llm = (2000 * 3 + 500 * 15) / 1e6 // Sonnet 4.6
    expect(c.usd).toBeCloseTo(voice + llm)
    expect(c.amounts.llm_tokens).toBe(2500)
    expect(c.usdByKind.llm_tokens).toBeCloseTo(llm, 8)
    expect(c.freeChatMinutes ?? 0).toBe(0) // daily mode does not use the free cap
  })

  it('does not reset an existing card schedule', async () => {
    await db.doc(`users/${uid}/cards/w_conto`).set({ cardId: 'w_conto', ease: 2.8, intervalDays: 6, repetitions: 3, source: 'story' })
    await handlePostCall(deps, signed(payload(talk)))
    const card = (await db.doc(`users/${uid}/cards/w_conto`).get()).data()!
    expect(card).toMatchObject({ ease: 2.8, intervalDays: 6, source: 'story' })
  })

  it('a correction without a word becomes one pattern card, never reset', async () => {
    summaryReply = {
      ...(summaryReply as Record<string, unknown>),
      corrections: [
        { said: 'io voglio un caffè', better: 'Vorrei un caffè', wordId: '' },
        { said: 'la conta', better: 'il conto', wordId: 'w_conto' },
      ],
    }
    await handlePostCall(deps, signed(payload(talk)))
    const id = patternCardId('Vorrei un caffè')
    expect(id).toMatch(/^p_[0-9a-f]{12}$/)
    const card = (await db.doc(`users/${uid}/cards/${id}`).get()).data()!
    expect(card).toMatchObject({
      cardId: id, kind: 'pattern', front: 'Vorrei un caffè', back: 'io voglio un caffè',
      source: 'chat', ease: 2.5, intervalDays: 0, repetitions: 0,
    })
    expect((await db.doc(`users/${uid}/cards/w_conto`).get()).data()!.kind).toBeUndefined()

    await db.doc(`users/${uid}/cards/${id}`).update({ intervalDays: 6, repetitions: 3 })
    const again = await db.collection(`users/${uid}/cards`).where('kind', '==', 'pattern').get()
    expect(again.size).toBe(1)
  })

  it('the same correction in another session does not add a second card', async () => {
    summaryReply = {
      ...(summaryReply as Record<string, unknown>),
      corrections: [{ said: 'io voglio un caffè', better: 'Vorrei un caffè', wordId: '' }],
    }
    const id = patternCardId('Vorrei un caffè')
    await db.doc(`users/${uid}/cards/${id}`).set({
      cardId: id, kind: 'pattern', front: 'Vorrei un caffè', back: 'voglio caffè',
      ease: 2.6, intervalDays: 6, repetitions: 3, source: 'chat',
    })
    await handlePostCall(deps, signed(payload(talk)))
    const card = (await db.doc(`users/${uid}/cards/${id}`).get()).data()!
    expect(card).toMatchObject({ intervalDays: 6, back: 'voglio caffè' })
    // The repeated mistake is counted (adaptive review puts it first).
    expect(card.errors).toBe(1)
  })

  it('counts each correction as an error on its card', async () => {
    summaryReply = {
      ...(summaryReply as Record<string, unknown>),
      corrections: [
        { said: 'io voglio un caffè', better: 'Vorrei un caffè', wordId: '' },
        { said: 'la conta', better: 'il conto', wordId: 'w_conto' },
      ],
    }
    await db.doc(`users/${uid}/cards/w_conto`).set({ cardId: 'w_conto', ease: 2.8, intervalDays: 6, repetitions: 3, source: 'story', errors: 2 })
    await handlePostCall(deps, signed(payload(talk)))
    expect((await db.doc(`users/${uid}/cards/w_conto`).get()).data()!.errors).toBe(3)
    expect((await db.doc(`users/${uid}/cards/${patternCardId('Vorrei un caffè')}`).get()).data()!.errors).toBe(1)
  })

  it('a retried webhook does not double-log cost or duplicate memories', async () => {
    const req = signed(payload(talk))
    await handlePostCall(deps, req)
    const before = await costDoc()
    const again = await handlePostCall(deps, req)
    expect(again.status).toBe(200)
    expect(create).toHaveBeenCalledTimes(1)
    expect((await costDoc()).usd).toBeCloseTo(before.usd)
    expect((await db.collection(`users/${uid}/memories`).get()).size).toBe(1)
  })

  it('free mode adds the minutes to today\'s free-chat usage', async () => {
    await db.doc(`users/${uid}/chatSessions/${sessionId}`).update({ mode: 'free', dayId: null })
    await handlePostCall(deps, signed(payload(talk)))
    expect((await costDoc()).freeChatMinutes).toBeCloseTo(2.5)
  })

  it('refusal stores summary null and still logs cost', async () => {
    summaryReply = 'refusal'
    const r = await handlePostCall(deps, signed(payload(talk)))
    expect(r.status).toBe(200)
    const s = (await db.doc(`users/${uid}/chatSessions/${sessionId}`).get()).data()!
    expect(s.status).toBe('ended')
    expect(s.summary).toBeNull()
    const c = await costDoc()
    expect(c.usdByKind.voice_minutes).toBeCloseTo(0.22)
    expect(c.usdByKind.llm_tokens).toBeCloseTo((100 * 3) / 1e6, 8)
    expect((await db.collection(`users/${uid}/cards`).get()).size).toBe(0)
  })

  it('ignores signed payloads without our dynamic variables (200, not 404)', async () => {
    const body = JSON.stringify({
      type: 'post_call_transcription',
      data: { conversation_id: 'conv_x', transcript: [], conversation_initiation_client_data: { dynamic_variables: {} } },
    })
    const r = await handlePostCall(deps, signed(body))
    expect(r).toEqual({ status: 200, body: { ignored: true } })
    expect(create).not.toHaveBeenCalled()
  })

  it('logs the voice cost with the claim even if summarizing then fails', async () => {
    create.mockRejectedValueOnce(new Error('network'))
    const r = await handlePostCall(deps, signed(payload(talk)))
    expect(r.status).toBe(200)
    expect((await costDoc()).usdByKind.voice_minutes).toBeCloseTo(0.22)
    const s = (await db.doc(`users/${uid}/chatSessions/${sessionId}`).get()).data()!
    expect(s.summary).toBeNull()
  })

  it('ignores other webhook types', async () => {
    const body = JSON.stringify({ type: 'post_call_audio', data: {} })
    const r = await handlePostCall(deps, signed(body))
    expect(r.status).toBe(200)
  })
})
