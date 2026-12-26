import { randomUUID } from 'node:crypto'
import { beforeEach, describe, expect, it } from 'vitest'
import { createRateLimit, joinWaitlist, waitlistId } from '../../src/waitlist/joinWaitlist.js'
import { testDb } from '../support/emulator.js'

const db = testDb()
const now = new Date('2026-12-26T10:00:00Z')
let email: string
beforeEach(() => { email = `${randomUUID()}@example.com` })

const join = (body: unknown, method = 'POST', allow = () => true) =>
  joinWaitlist({ db, now: () => now, allow }, { method, ip: '1.1.1.1', body })
const saved = (address: string) => db.doc(`waitlist/${waitlistId(address)}`).get()

describe('joinWaitlist', () => {
  it('saves the address, tidied, with the time', async () => {
    expect(await join({ email: `  ${email.toUpperCase()} ` })).toEqual({ status: 200, body: { ok: true } })
    const doc = await saved(email)
    expect(doc.get('email')).toBe(email)
    expect(doc.get('createdAt').toDate()).toEqual(now)
  })

  it('answers a second sign-up the same way and keeps the first date', async () => {
    await join({ email })
    const later = await joinWaitlist(
      { db, now: () => new Date('2027-01-01T00:00:00Z'), allow: () => true },
      { method: 'POST', ip: '1.1.1.1', body: { email } },
    )
    expect(later).toEqual({ status: 200, body: { ok: true } })
    expect((await saved(email)).get('createdAt').toDate()).toEqual(now)
  })

  it.each([undefined, null, {}, { email: 5 }, { email: '' }, { email: 'sam' }, { email: 'sam@home' },
    { email: 'a b@example.com' }, { email: 'a@b@example.com' }, { email: `${'a'.repeat(250)}@example.com` }])(
    'refuses %j', async (body) => {
      expect(await join(body)).toEqual({ status: 400, body: { error: 'invalid-email' } })
    })

  it('pretends to accept a bot that fills the hidden field, and saves nothing', async () => {
    expect((await join({ email, website: 'https://spam.example' })).status).toBe(200)
    expect((await saved(email)).exists).toBe(false)
  })

  it('takes only POST', async () => {
    expect((await join({ email }, 'GET')).status).toBe(405)
  })

  it('stops an address that asks too often, and saves nothing', async () => {
    expect(await join({ email }, 'POST', () => false)).toEqual({ status: 429, body: { error: 'too-many' } })
    expect((await saved(email)).exists).toBe(false)
  })
})

describe('createRateLimit', () => {
  it('counts each caller on its own and starts again after the window', () => {
    let time = 0
    const allow = createRateLimit({ max: 2, windowMs: 1000, now: () => time })
    expect([allow('a'), allow('a'), allow('a'), allow('b')]).toEqual([true, true, false, true])
    time = 1000
    expect(allow('a')).toBe(true)
  })
})
