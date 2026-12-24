import { Timestamp } from 'firebase-admin/firestore'
import { expect, it } from 'vitest'
import { freeChatLimitFor, isEntitled } from '../../src/billing/entitlement.js'

it('requires a strictly future premiumUntil', () => {
  const now = new Date(5000)
  expect(isEntitled(undefined, now)).toBe(false)
  expect(isEntitled({premiumUntil: Timestamp.fromDate(now)}, now)).toBe(false)
  expect(isEntitled({premiumUntil: Timestamp.fromMillis(5001)}, now)).toBe(true)
  expect(freeChatLimitFor(false, 7)).toBe(7)
  expect(freeChatLimitFor(true, 7)).toBe(30)
})

it('ignores tripPassUntil', () => {
  expect(isEntitled({tripPassUntil: Timestamp.fromMillis(9e12)}, new Date(5000))).toBe(false)
})
