import { beforeEach, expect, it } from 'vitest'
import { handleRevenueCatEvent } from '../../src/billing/revenuecatWebhook.js'
import { testDb, uniqueUid } from '../support/emulator.js'

const db = testDb()
const purchase = Date.UTC(2027, 0, 1)
const day = 86400000
let uid: string
beforeEach(() => { uid = uniqueUid() })
const ref = () => db.doc(`entitlements/${uid}`)
function send(type: string, fields = {}, authorization = 'Bearer test') {
  return handleRevenueCatEvent({db, secret: 'test'}, {authorization, event: {
    type, id: type, app_user_id: uid, product_id: 'gatto_annual', purchased_at_ms: purchase,
    expiration_at_ms: purchase + 365 * day, ...fields,
  }})
}

it('rejects invalid authorization and ignores unknown events', async () => {
  expect(await send('INITIAL_PURCHASE', {}, 'Bearer nope')).toBe(401)
  expect(await send('TEST')).toBe(200)
  expect((await ref().get()).exists).toBe(false)
})

it('applies annual renewals once and preserves access until expiry', async () => {
  await send('INITIAL_PURCHASE')
  expect((await ref().get()).get('premiumUntil').toMillis()).toBe(purchase + 365 * day)
  const expiry = purchase + 730 * day
  for (const type of ['RENEWAL','PRODUCT_CHANGE','CANCELLATION','BILLING_ISSUE']) {
    await send(type, { expiration_at_ms: expiry })
    expect((await ref().get()).get('premiumUntil').toMillis()).toBe(expiry)
  }
  await send('EXPIRATION', {expiration_at_ms: expiry})
  await send('RENEWAL')
  expect((await ref().get()).get('premiumUntil')).toBeNull()
})

it('ignores older events', async () => {
  await send('INITIAL_PURCHASE', {event_timestamp_ms: purchase})
  await send('EXPIRATION', {event_timestamp_ms: purchase - 1})
  expect((await ref().get()).get('premiumUntil').toMillis()).toBe(purchase + 365 * day)
})

it('ignores gatto_trip_pass events', async () => {
  for (const type of ['INITIAL_PURCHASE', 'NON_RENEWING_PURCHASE']) {
    expect(await send(type, {product_id: 'gatto_trip_pass'})).toBe(200)
  }
  expect((await ref().get()).exists).toBe(false)
})
