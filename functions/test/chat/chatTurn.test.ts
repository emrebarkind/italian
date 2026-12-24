import { Timestamp } from 'firebase-admin/firestore'
import { beforeEach, describe, expect, it, vi } from 'vitest'
import { CHAT_MODEL, MAX_USER_TURNS, asrDisagreement, chatTurn, endChat, type ChatTurnDeps } from '../../src/chat/chatTurn.js'
import type { MessagesClient } from '../../src/chat/summarize.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
const now = new Date('2026-12-24T10:01:00Z')
const startedAt = Timestamp.fromDate(new Date('2026-12-24T10:00:00Z'))

let uid: string
let create: ReturnType<typeof vi.fn>
let transcribe: ReturnType<typeof vi.fn>
let speak: ReturnType<typeof vi.fn>
let deps: ChatTurnDeps

const claudeReply = (text: string) => ({
  content: [{ type: 'text', text }],
  stop_reason: 'end_turn',
  usage: { input_tokens: 1000, output_tokens: 30 },
})

const sessionRef = () => db.doc(`users/${uid}/chatSessions/s1`)

beforeEach(async () => {
  uid = uniqueUid()
  create = vi.fn(async () => claudeReply('Perfetto! Un caffè. Altro?'))
  transcribe = vi.fn(async () => ({ text: 'Io volere un caffè', seconds: 2, costUsd: 0.0002 }))
  speak = vi.fn(async () => ({ audio: new Uint8Array([7, 8, 9]), costUsd: 0.0004 }))
  deps = {
    db,
    anthropic: { messages: { create } } as unknown as MessagesClient,
    speech: { transcribe, speak },
    now: () => now,
  }
  await db.doc(`users/${uid}`).set({ name: 'Emre', timezone: 'UTC' })
  await sessionRef().set({
    status: 'started',
    transport: 'push_to_talk',
    mode: 'daily',
    maxCallSeconds: 300,
    startedAt,
    conversationId: null,
    systemPrompt: 'You are Gatto.',
    targetWords: [],
    turns: [{ role: 'gatto', text: 'Ciao Emre! Cominciamo?' }],
  })
})

describe('chatTurn', () => {
  it('requires sign-in and a valid session id', async () => {
    await expect(chatTurn(deps, undefined, { sessionId: 's1' })).rejects.toMatchObject({ code: 'unauthenticated' })
    await expect(chatTurn(deps, uid, { sessionId: 'a/b' })).rejects.toMatchObject({ code: 'invalid-argument' })
    await expect(chatTurn(deps, uid, { sessionId: 'nope' })).rejects.toMatchObject({ code: 'not-found' })
  })

  it('speaks the opener when called with no input before the learner talks', async () => {
    const r = await chatTurn(deps, uid, { sessionId: 's1' })
    expect(r).toEqual({ userText: null, replyText: 'Ciao Emre! Cominciamo?', replyAudioBase64: 'BwgJ', ended: false })
    expect(create).not.toHaveBeenCalled()
  })

  it('transcribes the audio, asks Claude with the whole history and speaks the reply', async () => {
    const r = await chatTurn(deps, uid, { sessionId: 's1', audioBase64: 'QUJD', format: 'm4a' })
    expect(transcribe).toHaveBeenCalledWith('QUJD', 'm4a')
    expect(r).toEqual({
      userText: 'Io volere un caffè',
      replyText: 'Perfetto! Un caffè. Altro?',
      replyAudioBase64: 'BwgJ',
      ended: false,
      correction: null,
    })
    const req = create.mock.calls.map((c: unknown[]) => c[0] as any).find((p: any) => !p.output_config)
    expect(req.model).toBe(CHAT_MODEL)
    expect(req.system).toBe('You are Gatto.')
    expect(req.messages).toEqual([
      { role: 'user', content: '(The chat starts.)' },
      { role: 'assistant', content: 'Ciao Emre! Cominciamo?' },
      { role: 'user', content: 'Io volere un caffè' },
    ])
    const turns = (await sessionRef().get()).get('turns')
    expect(turns).toEqual([
      { role: 'gatto', text: 'Ciao Emre! Cominciamo?' },
      { role: 'user', text: 'Io volere un caffè' },
      { role: 'gatto', text: 'Perfetto! Un caffè. Altro?' },
    ])
    const cost = (await db.doc(`costs/2026-12-24/users/${uid}`).get()).data()!
    expect(Object.keys(cost.usdByKind).sort()).toEqual(['llm_tokens', 'stt_seconds', 'tts_chars'])
  })

  it('accepts typed text without transcribing', async () => {
    const r = await chatTurn(deps, uid, { sessionId: 's1', text: '  Un caffè  ' })
    expect(transcribe).not.toHaveBeenCalled()
    expect(r.userText).toBe('Un caffè')
  })

  it('returns no reply when nothing was heard', async () => {
    transcribe.mockResolvedValueOnce({ text: '  ', seconds: 1, costUsd: 0.0001 })
    const r = await chatTurn(deps, uid, { sessionId: 's1', audioBase64: 'QUJD', format: 'm4a' })
    expect(r).toEqual({ userText: '', replyText: null, replyAudioBase64: null, ended: false })
    expect(create).not.toHaveBeenCalled()
    expect((await sessionRef().get()).get('turns')).toHaveLength(1)
  })

  it('strips the end marker and reports the end', async () => {
    create.mockResolvedValueOnce(claudeReply('Bravo! Ciao, a presto! <end/>'))
    const r = await chatTurn(deps, uid, { sessionId: 's1', text: 'Grazie, ciao' })
    expect(r.replyText).toBe('Bravo! Ciao, a presto!')
    expect(r.ended).toBe(true)
    expect(speak).toHaveBeenCalledWith('Bravo! Ciao, a presto!')
  })

  it('still returns the text when speech fails', async () => {
    speak.mockRejectedValueOnce(new Error('tts down'))
    const r = await chatTurn(deps, uid, { sessionId: 's1', text: 'Un caffè' })
    expect(r.replyText).toBe('Perfetto! Un caffè. Altro?')
    expect(r.replyAudioBase64).toBeNull()
  })

  it('rejects bad audio input', async () => {
    await expect(chatTurn(deps, uid, { sessionId: 's1', audioBase64: 'QUJD', format: 'exe' })).rejects.toMatchObject({
      code: 'invalid-argument',
    })
    await expect(
      chatTurn(deps, uid, { sessionId: 's1', audioBase64: 'A'.repeat(3_000_001), format: 'm4a' }),
    ).rejects.toMatchObject({ code: 'invalid-argument' })
  })

  it('refuses turns after the time limit, after the turn limit and on ended sessions', async () => {
    deps.now = () => new Date('2026-12-24T10:06:00Z')
    await expect(chatTurn(deps, uid, { sessionId: 's1', text: 'Ciao' })).rejects.toMatchObject({
      code: 'failed-precondition',
    })
    deps.now = () => now
    const many = Array.from({ length: MAX_USER_TURNS }, () => [
      { role: 'user', text: 'x' },
      { role: 'gatto', text: 'y' },
    ]).flat()
    await sessionRef().update({ turns: [{ role: 'gatto', text: 'Ciao' }, ...many] })
    await expect(chatTurn(deps, uid, { sessionId: 's1', text: 'Ciao' })).rejects.toMatchObject({
      code: 'failed-precondition',
    })
    await sessionRef().update({ status: 'ended' })
    await expect(chatTurn(deps, uid, { sessionId: 's1', text: 'Ciao' })).rejects.toMatchObject({
      code: 'failed-precondition',
    })
  })

  it('refuses voice-agent sessions', async () => {
    await sessionRef().update({ transport: 'voice_agent' })
    await expect(chatTurn(deps, uid, { sessionId: 's1', text: 'Ciao' })).rejects.toMatchObject({
      code: 'failed-precondition',
    })
  })
})

describe('second ASR (E5)', () => {
  it('stores how much a second transcript disagrees, without using it', async () => {
    deps.speech.transcribeAlt = vi.fn(async () => ({ text: 'Io voglio un caffè', seconds: 2, costUsd: 0.0001 }))
    const r = await chatTurn(deps, uid, { sessionId: 's1', audioBase64: 'QUJD', format: 'm4a' })
    expect(r.userText).toBe('Io volere un caffè')
    const ev = (await sessionRef().get()).get('turnEvals')[0]
    expect(ev.asr).toEqual({ alt: 'Io voglio un caffè', disagreement: 0.25 })
  })

  it('keeps the turn audio and scores pronunciation only when the chat ends', async () => {
    deps.speech.pronounce = vi.fn(async () => ({ score: 70, scores: null, reliable: true, mispronounced: [] }))
    await chatTurn(deps, uid, { sessionId: 's1', audioBase64: 'QUJD', format: 'm4a' })
    expect(deps.speech.pronounce).not.toHaveBeenCalled()
    expect((await sessionRef().collection('turnAudio').get()).size).toBe(1)
    await endChat(deps, uid, { sessionId: 's1' })
    expect(deps.speech.pronounce).toHaveBeenCalledWith('QUJD', 'm4a', 'Io volere un caffè')
    const p = (await sessionRef().get()).get('pronunciation')
    expect(p.turns).toEqual([{ turn: 1, score: 70, scores: null, reliable: true, mispronounced: [] }])
    expect(p.reliableAverage).toBe(70)
    expect((await sessionRef().collection('turnAudio').get()).size).toBe(0)
  })

  it('asrDisagreement is a word error rate', () => {
    expect(asrDisagreement('Io sono qui', 'io sono qui!')).toBe(0)
    expect(asrDisagreement('a b c d', 'a x c d')).toBe(0.25)
    expect(asrDisagreement('', '')).toBe(0)
  })
})

describe('live corrections', () => {
  it('the turn evaluator and the decision matrix add a "did you mean" for a meaning-breaking error', async () => {
    create.mockImplementation(async (p: any) =>
      p.output_config
        ? {
            content: [
              {
                type: 'text',
                text: JSON.stringify({
                  errors: [
                    { span: 'Io volere', corrected: 'Vorrei', severity: 'high', tag: 'infinitive', conceptId: '', confidence: 0.9 },
                  ],
                }),
              },
            ],
            stop_reason: 'end_turn',
            usage: { input_tokens: 100, output_tokens: 20 },
          }
        : claudeReply('Un caffè? Certo!'),
    )
    const r = await chatTurn(deps, uid, { sessionId: 's1', text: 'Io volere un caffè' })
    expect(r.replyText).toBe('Un caffè? Certo!')
    expect(r.correction).toEqual({ action: 'confirm', span: 'Io volere', corrected: 'Vorrei', showRuleCard: false })
    const s = (await sessionRef().get()).data()!
    expect(s.liveCorrections).toBe(1)
    expect(s.turnErrorTags).toEqual(['infinitive'])
    expect(s.turnEvals).toHaveLength(1)
  })
})

describe('endChat', () => {
  it('ends the session once with the turns as transcript and the real duration', async () => {
    await chatTurn(deps, uid, { sessionId: 's1', text: 'Un caffè' })
    create.mockResolvedValueOnce({
      content: [{ type: 'text', text: 'not json' }],
      stop_reason: 'end_turn',
      usage: { input_tokens: 10, output_tokens: 10 },
    })
    const r = await endChat(deps, uid, { sessionId: 's1' })
    expect(r.status).toBe('ended')
    const s = (await sessionRef().get()).data()!
    expect(s.status).toBe('ended')
    expect(s.userSpoke).toBe(true)
    expect(s.durationSecs).toBe(60)
    expect(s.transcript).toHaveLength(3)
    expect(await endChat(deps, uid, { sessionId: 's1' })).toEqual({ status: 'ended' })
  })

  it('marks a session where the learner never spoke as empty', async () => {
    expect(await endChat(deps, uid, { sessionId: 's1' })).toEqual({ status: 'empty' })
  })
})

describe('student model', () => {
  it('endChat turns concept evidence into concept_mastery', async () => {
    await sessionRef().update({ concepts: [{ id: 'it.essere.present', name: 'Essere', ruleEn: 'Sono, sei, è.' }] })
    await chatTurn(deps, uid, { sessionId: 's1', text: 'Io è stanco' })
    create.mockResolvedValueOnce({
      content: [
        {
          type: 'text',
          text: JSON.stringify({
            score: 60,
            scoreReason: 'Good effort.',
            savedPhrases: [],
            usedWordIds: [],
            corrections: [],
            memories: [],
            errors: [{ span: 'Io è', type: 'grammar', tag: 'essere_wrong_person', severity: 'medium', confidence: 0.9 }],
            primaryError: null,
            conceptUpdates: [
              { conceptId: 'it.essere.present', outcome: 'error', evidence: 'Io è stanco', errorTag: 'essere_wrong_person' },
            ],
          }),
        },
      ],
      stop_reason: 'end_turn',
      usage: { input_tokens: 10, output_tokens: 10 },
    })
    await endChat(deps, uid, { sessionId: 's1' })
    const m = (await db.doc(`users/${uid}/concept_mastery/it.essere.present`).get()).data()!
    expect(m.errors).toBe(1)
    expect(m.pKnown).toBeLessThan(0.2)
    expect(m.recentErrorTags).toEqual(['essere_wrong_person'])
    expect(m.lastSessionId).toBe('s1')
    const ev = await db.collection(`users/${uid}/concept_evidence`).get()
    expect(ev.docs.map((d) => d.get('outcome'))).toEqual(['error'])
  })
})

