import { beforeEach, describe, expect, it, vi } from 'vitest'
import type { MessagesClient } from '../../src/chat/summarize.js'
import { TRANSLATE_MODEL, translateLine } from '../../src/chat/translateLine.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
let uid: string
let create: ReturnType<typeof vi.fn>
let deps: Parameters<typeof translateLine>[0]

beforeEach(async () => {
  uid = uniqueUid()
  create = vi.fn(async () => ({
    content: [{ type: 'text', text: 'Good morning! What will you have?' }],
    stop_reason: 'end_turn',
    usage: { input_tokens: 100, output_tokens: 20 },
  }))
  deps = {
    db,
    anthropic: { messages: { create } } as unknown as MessagesClient,
    now: () => new Date('2026-12-22T10:00:00Z'),
  }
  await db.doc(`users/${uid}`).set({ name: 'Emre', timezone: 'UTC' })
  await db.doc(`users/${uid}/chatSessions/s1`).set({ status: 'started', mode: 'daily' })
})

describe('translateLine', () => {
  it('translates with the translate-role model (Sonnet 4.6) at low effort, no thinking, caches and logs cost', async () => {
    const r = await translateLine(deps, uid, { sessionId: 's1', text: 'Buongiorno! Cosa prendi?' })
    expect(r).toEqual({ translationEn: 'Good morning! What will you have?' })
    const params = create.mock.calls[0][0] as Record<string, any>
    expect(params.model).toBe(TRANSLATE_MODEL)
    expect(TRANSLATE_MODEL).toBe('claude-sonnet-4-6')
    expect(params).not.toHaveProperty('thinking')
    expect(params.output_config).toEqual({ effort: 'low' })
    expect(params.system).toMatch(/return only the translation/)
    expect(params.system).toContain('Gatto, a friendly yellow cat who speaks Italian')
    expect(params.system).toMatch(/no emojis/)
    expect(params.system).toMatch(/stage directions/)
    expect(params).not.toHaveProperty('temperature')

    const again = await translateLine(deps, uid, { sessionId: 's1', text: 'Buongiorno! Cosa prendi?' })
    expect(again.translationEn).toBe('Good morning! What will you have?')
    expect(create).toHaveBeenCalledTimes(1)

    const cache = await db.collection(`users/${uid}/chatSessions/s1/translations`).get()
    expect(cache.size).toBe(1)
    const cost = (await db.doc(`costs/2026-12-22/users/${uid}`).get()).data()!
    expect(cost.amounts.llm_tokens).toBe(120)
    expect(cost.usdByKind.llm_tokens).toBeCloseTo((100 * 3 + 20 * 15) / 1e6, 8)
  })

  it('requires sign-in, an own session and text up to 500 chars', async () => {
    await expect(translateLine(deps, undefined, { sessionId: 's1', text: 'Ciao' })).rejects.toMatchObject({ code: 'unauthenticated' })
    await expect(translateLine(deps, uniqueUid(), { sessionId: 's1', text: 'Ciao' })).rejects.toMatchObject({ code: 'not-found' })
    await expect(translateLine(deps, uid, { sessionId: 's1', text: 'x'.repeat(501) })).rejects.toMatchObject({ code: 'invalid-argument' })
    await expect(translateLine(deps, uid, { sessionId: 's1', text: ' ' })).rejects.toMatchObject({ code: 'invalid-argument' })
    expect(create).not.toHaveBeenCalled()
  })

  it('refusal is unavailable and not cached', async () => {
    create.mockResolvedValueOnce({ content: [], stop_reason: 'refusal', usage: { input_tokens: 10, output_tokens: 0 } })
    await expect(translateLine(deps, uid, { sessionId: 's1', text: 'Ciao' })).rejects.toMatchObject({ code: 'unavailable' })
    expect((await db.collection(`users/${uid}/chatSessions/s1/translations`).get()).size).toBe(0)
  })
})
