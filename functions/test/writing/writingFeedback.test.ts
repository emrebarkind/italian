import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { MessagesClient } from '../../src/chat/summarize.js'
import { patternCardId } from '../../src/chat/postCallWebhook.js'
import { claudeModel } from '../../src/llm/models.js'
import {
  MAX_WRITING_CHARS,
  WRITING_MODEL,
  countSentences,
  parseWritingFeedback,
  writingFeedback,
} from '../../src/writing/writingFeedback.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
let uid: string
let create: ReturnType<typeof vi.fn>
let deps: Parameters<typeof writingFeedback>[0]

const TEXT = 'Ciao! Io sono Emre. Io ho andato a Roma ieri. Mi piace il caffè.'
const FEEDBACK = {
  corrections: [
    { said: 'Io ho andato a Roma ieri.', better: 'Sono andato a Roma ieri.', note: 'Andare takes essere.' },
    { said: 'Io sono Emre.', better: 'Mi chiamo Emre.', note: 'The usual way to say your name.' },
  ],
  rewrite: 'Ciao! Mi chiamo Emre. Sono andato a Roma ieri. Mi piace il caffè.',
  scores: { task: 4, grammar: 2, vocabulary: 3 },
}

const reply = (body: unknown, stop = 'end_turn') => ({
  content: [{ type: 'text', text: JSON.stringify(body) }],
  stop_reason: stop,
  usage: { input_tokens: 800, output_tokens: 300 },
})

beforeEach(async () => {
  uid = uniqueUid()
  create = vi.fn(async () => reply(FEEDBACK))
  deps = {
    db,
    anthropic: { messages: { create } } as unknown as MessagesClient,
    now: () => new Date('2026-12-24T10:00:00Z'),
  }
  await db.doc(`users/${uid}`).set({ name: 'Emre', timezone: 'UTC' })
})

const input = (over: Record<string, unknown> = {}) => ({
  text: TEXT,
  prompt: 'Tell Gatto about your week.',
  cefr: 'A1',
  ...over,
})

describe('countSentences', () => {
  it('counts sentence-ending punctuation runs and a trailing fragment', () => {
    expect(countSentences('Ciao. Come stai? Bene!')).toBe(3)
    expect(countSentences('Ciao... Sono io')).toBe(2)
    expect(countSentences('   ')).toBe(0)
  })
})

describe('writingFeedback', () => {
  it('uses the writingFeedback role model', () => {
    expect(WRITING_MODEL).toBe(claudeModel('writingFeedback'))
  })

  it('rejects 601 characters, too few or too many sentences, a bad cefr and no sign-in', async () => {
    const long = `${'Ciao. '.repeat(3)}${'a'.repeat(MAX_WRITING_CHARS)}`.slice(0, MAX_WRITING_CHARS + 1)
    expect(long.length).toBe(601)
    await expect(writingFeedback(deps, uid, input({ text: long }))).rejects.toMatchObject({ code: 'invalid-argument' })
    await expect(writingFeedback(deps, uid, input({ text: 'Ciao. Sono Emre.' }))).rejects.toMatchObject({
      code: 'invalid-argument',
    })
    await expect(writingFeedback(deps, uid, input({ text: 'A. B. C. D. E. F.' }))).rejects.toMatchObject({
      code: 'invalid-argument',
    })
    await expect(writingFeedback(deps, uid, input({ cefr: 'C2' }))).rejects.toMatchObject({ code: 'invalid-argument' })
    await expect(writingFeedback(deps, uid, input({ prompt: '' }))).rejects.toMatchObject({ code: 'invalid-argument' })
    await expect(writingFeedback(deps, undefined, input())).rejects.toMatchObject({ code: 'unauthenticated' })
    expect(create).not.toHaveBeenCalled()
  })

  it('returns schema-shaped feedback, logs one cost and stores the writing', async () => {
    const r = await writingFeedback(deps, uid, input())
    expect(r).toEqual(FEEDBACK)
    const params = create.mock.calls[0][0] as Record<string, any>
    expect(params.model).toBe(WRITING_MODEL)
    expect(params.output_config.format.type).toBe('json_schema')
    expect(params.messages[0].content).toContain(TEXT)
    const cost = (await db.doc(`costs/2026-12-24/users/${uid}`).get()).data()!
    expect(cost.amounts.llm_tokens).toBe(1100)
    const writings = await db.collection(`users/${uid}/writings`).get()
    expect(writings.size).toBe(1)
    expect(writings.docs[0].data()).toMatchObject({ text: TEXT, cefr: 'A1', scores: FEEDBACK.scores })
  })

  it('two corrections become two writing pattern cards, never reset on a repeat', async () => {
    await writingFeedback(deps, uid, input())
    const id = patternCardId('Sono andato a Roma ieri.')
    await db.doc(`users/${uid}/cards/${id}`).update({ repetitions: 3 })
    await writingFeedback(deps, uid, input())
    const cards = await db.collection(`users/${uid}/cards`).get()
    expect(cards.size).toBe(2)
    const card = (await db.doc(`users/${uid}/cards/${id}`).get()).data()!
    expect(card).toMatchObject({
      kind: 'pattern',
      source: 'writing',
      front: 'Sono andato a Roma ieri.',
      back: 'Io ho andato a Roma ieri.',
      repetitions: 3,
      errors: 2,
    })
  })

  it('a refusal or invalid output is unavailable but its cost is still logged', async () => {
    create.mockResolvedValueOnce(reply({}, 'refusal'))
    await expect(writingFeedback(deps, uid, input())).rejects.toMatchObject({ code: 'unavailable' })
    create.mockResolvedValueOnce(reply({ corrections: [], rewrite: 'x', scores: { task: 9 } }))
    await expect(writingFeedback(deps, uid, input())).rejects.toMatchObject({ code: 'unavailable' })
    const cost = (await db.doc(`costs/2026-12-24/users/${uid}`).get()).data()!
    expect(cost.amounts.llm_tokens).toBe(2200)
    expect((await db.collection(`users/${uid}/writings`).get()).size).toBe(0)
  })
})

describe('parseWritingFeedback', () => {
  it('clamps nothing: out-of-range scores are rejected, extra corrections dropped', () => {
    expect(() => parseWritingFeedback({ ...FEEDBACK, scores: { task: 5, grammar: 0, vocabulary: 0 } })).toThrow()
    const many = { ...FEEDBACK, corrections: Array(8).fill(FEEDBACK.corrections[0]) }
    expect(parseWritingFeedback(many).corrections).toHaveLength(5)
  })
})
