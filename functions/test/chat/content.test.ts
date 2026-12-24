import { describe, expect, it, vi } from 'vitest'
import { SanityContentSource, parseDayId } from '../../src/chat/content.js'
import { fetchConversationToken } from '../../src/chat/elevenlabs.js'

const ok = (result: unknown) => ({ ok: true, status: 200, json: async () => result })

describe('SanityContentSource', () => {
  it('queries approved content only, with GROQ params', async () => {
    const fetchImpl = vi.fn(async (_url: string) =>
      ok({
        result: {
          grammarFocus: "c'è / ci sono",
          concepts: [
            { id: 'it.essere.present', name: 'Essere', ruleEn: 'Sono, sei, è.' },
            { id: 'bad' },
          ],
          chat: {
            gattoRole: 'Barista',
            userTask: 'Order',
            targetPhrases: ['Un caffè'],
            targetWords: [{ id: 'w_caffe', italian: 'il caffè', english: 'coffee' }],
            cultureNotes: [{ title: 'Al banco', body: 'Standing is cheaper.' }],
          },
        },
      }),
    )
    const src = new SanityContentSource('proj', 'production', fetchImpl)
    const s = await src.dailyScenario('rome-2')
    expect(s?.cultureNotes[0].body).toBe('Standing is cheaper.')
    const url = new URL(fetchImpl.mock.calls[0][0])
    expect(url.host).toBe('proj.apicdn.sanity.io')
    expect(url.searchParams.get('$region')).toBe('"rome"')
    expect(url.searchParams.get('$number')).toBe('2')
    const q = url.searchParams.get('query')!
    expect(q).toContain('"gattoRole": giuliaRole')
    expect(s?.gattoRole).toBe('Barista')
    expect(s?.grammarFocus).toBe("c'è / ci sono")
    expect(q).toContain('grammarFocus')
    expect(q.match(/status == "approved"/g)?.length).toBe(5)
    expect(s?.concepts).toEqual([{ id: 'it.essere.present', name: 'Essere', ruleEn: 'Sono, sei, è.' }])
  })

  it('returns null when nothing approved exists', async () => {
    const src = new SanityContentSource('p', 'd', async () => ok({ result: null }))
    expect(await src.dailyScenario('rome-2')).toBeNull()
    expect(await src.word('w_x')).toBeNull()
    expect(await src.dailyScenario('../x')).toBeNull()
  })

  it('a pattern is approved only when an approved day teaches it (or its variant)', async () => {
    const fetchImpl = vi.fn(async (_url: string) => ok({ result: true }))
    const src = new SanityContentSource('proj', 'production', fetchImpl)
    expect(await src.isApprovedPattern('Vorrei un caffè.')).toBe(true)
    const url = new URL(fetchImpl.mock.calls[0][0])
    expect(url.searchParams.get('$text')).toBe('"Vorrei un caffè."')
    const q = url.searchParams.get('query')!
    expect(q).toContain('_type == "day" && status == "approved"')
    expect(q).toContain('$text in patterns[].italian')
    expect(q).toContain('$text in patterns[].variantItalian')
    expect(await new SanityContentSource('p', 'd', async () => ok({ result: false })).isApprovedPattern('x')).toBe(
      false,
    )
    expect(await new SanityContentSource('p', 'd', async () => ok({ result: null })).isApprovedPattern('x')).toBe(false)
  })

  it('parses day ids', () => {
    expect(parseDayId('emilia-romagna-12')).toEqual({ region: 'emilia-romagna', number: 12 })
    expect(parseDayId('rome')).toBeNull()
  })
})

describe('fetchConversationToken', () => {
  it('calls the WebRTC token endpoint with xi-api-key', async () => {
    const fetchImpl = vi.fn(async (_url: string, _init: { headers: Record<string, string> }) =>
      ok({ token: 't', conversation_id: 'c' }),
    )
    expect(await fetchConversationToken('agent_1', 'key', fetchImpl)).toEqual({ token: 't', conversationId: 'c' })
    const [url, init] = fetchImpl.mock.calls[0]
    expect(url).toBe('https://api.elevenlabs.io/v1/convai/conversation/token?agent_id=agent_1')
    expect(init.headers['xi-api-key']).toBe('key')
  })

  it('throws on HTTP errors', async () => {
    await expect(
      fetchConversationToken('a', 'k', async () => ({ ok: false, status: 401, json: async () => ({}) })),
    ).rejects.toThrow(/401/)
  })
})
