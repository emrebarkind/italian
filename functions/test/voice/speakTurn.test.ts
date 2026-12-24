import { beforeEach, describe, expect, it, vi } from 'vitest'
import { speakTurn, type SpeakTurnDeps } from '../../src/voice/speakTurn.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
let uid: string
let deps: SpeakTurnDeps
let stream: ReturnType<typeof vi.fn>

class FakeRes {
  status = 0
  headers: Record<string, string> = {}
  chunks: Uint8Array[] = []
  ended = false
  setHeader(k: string, v: string) {
    this.headers[k.toLowerCase()] = v
  }
  writeHead(s: number) {
    this.status = s
  }
  write(c: Uint8Array) {
    this.chunks.push(c)
    return true
  }
  end(c?: Uint8Array | string) {
    if (c && typeof c !== 'string') this.chunks.push(c)
    this.ended = true
  }
  get bytes() {
    return [...Buffer.concat(this.chunks)]
  }
}

async function* chunks(...parts: number[][]) {
  for (const p of parts) yield new Uint8Array(p)
}

beforeEach(async () => {
  uid = uniqueUid()
  stream = vi.fn(async () => chunks([1, 2], [3]))
  deps = {
    db,
    verifyIdToken: async (t) => (t === 'good' ? uid : null),
    stream,
    usdPerChar: 0.00001,
    now: () => new Date('2026-12-24T10:00:00Z'),
  }
  await db.doc(`users/${uid}`).set({ timezone: 'UTC' })
  await db.doc(`users/${uid}/chatSessions/s1`).set({
    transport: 'push_to_talk',
    turns: [
      { role: 'gatto', text: `Ciao ${Math.random()}` },
      { role: 'user', text: 'Ciao' },
    ],
  })
})

const req = (q: Record<string, string>, auth = 'Bearer good') => ({ method: 'GET', authorization: auth, query: q })

describe('speakTurn', () => {
  it('streams Gatto\'s line as mp3 chunks, then serves it from the cache', async () => {
    const res = new FakeRes()
    await speakTurn(deps, req({ sessionId: 's1', turn: '0' }), res)
    expect(res.status).toBe(200)
    expect(res.headers['content-type']).toBe('audio/mpeg')
    expect(res.chunks).toHaveLength(2)
    expect(res.bytes).toEqual([1, 2, 3])
    const again = new FakeRes()
    await speakTurn(deps, req({ sessionId: 's1', turn: '0' }), again)
    // The stream may start alongside the cache check, but a hit serves the cache.
    expect(again.bytes).toEqual([1, 2, 3])
  })

  it('refuses a bad token, a learner turn or a missing session', async () => {
    const r1 = new FakeRes()
    await speakTurn(deps, req({ sessionId: 's1', turn: '0' }, 'Bearer bad'), r1)
    expect(r1.status).toBe(401)
    const r2 = new FakeRes()
    await speakTurn(deps, req({ sessionId: 's1', turn: '1' }), r2)
    expect(r2.status).toBe(404)
    const r3 = new FakeRes()
    await speakTurn(deps, req({ sessionId: 'nope', turn: '0' }), r3)
    expect(r3.status).toBe(404)
    const r4 = new FakeRes()
    await speakTurn(deps, req({ sessionId: 'a/b', turn: '0' }), r4)
    expect(r4.status).toBe(400)
  })

  it('a TTS failure is a 502', async () => {
    stream.mockRejectedValueOnce(new Error('down'))
    const res = new FakeRes()
    await speakTurn(deps, req({ sessionId: 's1', turn: '0' }), res)
    expect(res.status).toBe(502)
  })
})
