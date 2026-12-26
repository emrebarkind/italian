// Requires the Firestore emulator:
//   npx firebase-tools emulators:exec --only firestore "npm --prefix functions test"
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing'
import { deleteDoc, doc, getDoc, setDoc } from 'firebase/firestore'
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest'

let env: RulesTestEnvironment

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-viaggio',
    firestore: {
      rules: readFileSync(resolve(fileURLToPath(new URL('.', import.meta.url)), '../../firestore.rules'), 'utf8'),
    },
  })
})

afterAll(async () => {
  await env.cleanup()
})

beforeEach(async () => {
  await env.clearFirestore()
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore()
    await setDoc(doc(db, 'users/alice'), { name: 'Alice' })
    await setDoc(doc(db, 'users/bob'), { name: 'Bob' })
    await setDoc(doc(db, 'users/alice/chatSessions/s1'), { turns: 1 })
    await setDoc(doc(db, 'users/alice/memories/m1'), { fact: 'Has a dog' })
    await setDoc(doc(db, 'costs/2026-12-22/users/alice'), { usd: 0.01 })
  })
})

describe('users tree', () => {
  it('entitlements are owner-read and server-write only', async () => {
    const owner = env.authenticatedContext('alice').firestore()
    await assertSucceeds(getDoc(doc(owner, 'entitlements/alice')))
    await assertFails(getDoc(doc(owner, 'entitlements/bob')))
    await assertFails(setDoc(doc(owner, 'entitlements/alice'), {premiumUntil: 1}))
    await assertFails(setDoc(doc(owner, 'entitlements/alice/events/id'), {}))
  })
  it('owner can read and write own profile and subcollections', async () => {
    const db = env.authenticatedContext('alice').firestore()
    await assertSucceeds(getDoc(doc(db, 'users/alice')))
    await assertSucceeds(setDoc(doc(db, 'users/alice'), { name: 'A2' }))
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/days/d1'), { doneSteps: ['game'] }),
    )
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/cards/w1'), { ease: 2.5 }),
    )
    await assertSucceeds(getDoc(doc(db, 'users/alice/cards/w1')))
  })

  it('owner can write a card reviewed with FSRS (app-written fields)', async () => {
    const db = env.authenticatedContext('alice').firestore()
    const card = {
      cardId: 'w1',
      due: new Date('2026-12-27T09:00:00Z'),
      stability: 3.173,
      difficulty: 5.28,
      reps: 1,
      lapses: 0,
      fsrsState: 'review',
      scheduledDays: 3,
      lastReview: new Date('2026-12-24T09:00:00Z'),
      ease: 2.43,
      intervalDays: 3,
      repetitions: 1,
      source: 'story',
    }
    await assertSucceeds(setDoc(doc(db, 'users/alice/cards/w1'), card, { merge: true }))
    await assertSucceeds(setDoc(doc(db, 'users/alice/cards/p1'), { ...card, cardId: 'p1', lastReview: null }))
    const bob = env.authenticatedContext('bob').firestore()
    await assertFails(setDoc(doc(bob, 'users/alice/cards/w1'), card))
  })

  it('another user cannot read or write it', async () => {
    const db = env.authenticatedContext('bob').firestore()
    await assertFails(getDoc(doc(db, 'users/alice')))
    await assertFails(setDoc(doc(db, 'users/alice'), { name: 'x' }))
    await assertFails(getDoc(doc(db, 'users/alice/cards/w1')))
    await assertFails(setDoc(doc(db, 'users/alice/cards/w1'), { ease: 1 }))
  })

  it('unauthenticated access is denied', async () => {
    const db = env.unauthenticatedContext().firestore()
    await assertFails(getDoc(doc(db, 'users/alice')))
  })
})

describe('memories', () => {
  it('owner can read and delete but not create or update', async () => {
    const db = env.authenticatedContext('alice').firestore()
    await assertSucceeds(getDoc(doc(db, 'users/alice/memories/m1')))
    await assertFails(setDoc(doc(db, 'users/alice/memories/m2'), { fact: 'x' }))
    await assertFails(setDoc(doc(db, 'users/alice/memories/m1'), { fact: 'y' }))
    await assertSucceeds(deleteDoc(doc(db, 'users/alice/memories/m1')))
  })

  it("another user cannot delete someone else's memory", async () => {
    const db = env.authenticatedContext('bob').firestore()
    await assertFails(deleteDoc(doc(db, 'users/alice/memories/m1')))
  })
})

describe('costs', () => {
  it('clients cannot read or write costs', async () => {
    const db = env.authenticatedContext('alice').firestore()
    await assertFails(setDoc(doc(db, 'costs/2026-12-22/users/alice'), { usd: 0 }))
    await assertFails(getDoc(doc(db, 'costs/2026-12-22/users/alice')))
  })
})

describe('waitlist', () => {
  it('clients cannot read or write the waiting list (server writes it)', async () => {
    const db = env.authenticatedContext('alice').firestore()
    await assertFails(getDoc(doc(db, 'waitlist/w1')))
    await assertFails(setDoc(doc(db, 'waitlist/w1'), { email: 'sam@example.com' }))
  })
})

describe('flags', () => {
  it('clients cannot read or write flags (server writes them)', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'flags/f1'), { uid: 'alice', sessionId: 's1' })
    })
    const alice = env.authenticatedContext('alice').firestore()
    await assertFails(getDoc(doc(alice, 'flags/f1')))
    await assertFails(setDoc(doc(alice, 'flags/f2'), { uid: 'alice', sessionId: 's1' }))
    await assertFails(deleteDoc(doc(alice, 'flags/f1')))
  })
})

describe('chatSessions', () => {
  it('owner can read but not write; other user cannot read', async () => {
    const alice = env.authenticatedContext('alice').firestore()
    await assertSucceeds(getDoc(doc(alice, 'users/alice/chatSessions/s1')))
    await assertFails(setDoc(doc(alice, 'users/alice/chatSessions/s2'), { turns: 1 }))
    await assertFails(setDoc(doc(alice, 'users/alice/chatSessions/s1'), { turns: 2 }))
    await assertFails(deleteDoc(doc(alice, 'users/alice/chatSessions/s1')))
    const bob = env.authenticatedContext('bob').firestore()
    await assertFails(getDoc(doc(bob, 'users/alice/chatSessions/s1')))
  })

  it('translations cache: owner read-only, server-written', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'users/alice/chatSessions/s1/translations/t1'), { translationEn: 'Hi' })
    })
    const alice = env.authenticatedContext('alice').firestore()
    await assertSucceeds(getDoc(doc(alice, 'users/alice/chatSessions/s1/translations/t1')))
    await assertFails(setDoc(doc(alice, 'users/alice/chatSessions/s1/translations/t2'), { translationEn: 'x' }))
    const bob = env.authenticatedContext('bob').firestore()
    await assertFails(getDoc(doc(bob, 'users/alice/chatSessions/s1/translations/t1')))
  })
})

describe('skills', () => {
  const ev = { skill: 'reading', score: 0.5, source: 'game:rome-1' }
  it('owner writes valid evidence to their own skills only', async () => {
    const alice = env.authenticatedContext('alice').firestore()
    await assertSucceeds(setDoc(doc(alice, 'users/alice/skills/e1'), ev))
    await assertSucceeds(getDoc(doc(alice, 'users/alice/skills/e1')))
    await assertFails(setDoc(doc(alice, 'users/bob/skills/e1'), ev))
    await assertFails(setDoc(doc(alice, 'users/alice/skills/e2'), { ...ev, score: 1.5 }))
    await assertFails(setDoc(doc(alice, 'users/alice/skills/e3'), { ...ev, skill: 'dancing' }))
    const bob = env.authenticatedContext('bob').firestore()
    await assertFails(getDoc(doc(bob, 'users/alice/skills/e1')))
  })
})

describe('exams', () => {
  it('owner writes their own unit exam result; others cannot read it', async () => {
    const result = { scores: { listening: 0.8 }, passed: true, weakTopics: [] }
    const alice = env.authenticatedContext('alice').firestore()
    await assertSucceeds(setDoc(doc(alice, 'users/alice/exams/rome'), result))
    await assertSucceeds(getDoc(doc(alice, 'users/alice/exams/rome')))
    await assertFails(setDoc(doc(alice, 'users/alice/exams/milan'), { ...result, passed: 'yes' }))
    await assertFails(setDoc(doc(alice, 'users/bob/exams/rome'), result))
    const bob = env.authenticatedContext('bob').firestore()
    await assertFails(getDoc(doc(bob, 'users/alice/exams/rome')))
  })
})

describe('writings', () => {
  it('owner can read but not write; other user cannot read', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'users/alice/writings/w1'), { text: 'Ciao.' })
    })
    const alice = env.authenticatedContext('alice').firestore()
    await assertSucceeds(getDoc(doc(alice, 'users/alice/writings/w1')))
    await assertFails(setDoc(doc(alice, 'users/alice/writings/w2'), { text: 'x' }))
    const bob = env.authenticatedContext('bob').firestore()
    await assertFails(getDoc(doc(bob, 'users/alice/writings/w1')))
  })
})

describe('other paths', () => {
  it('another user cannot read costs', async () => {
    const db = env.authenticatedContext('bob').firestore()
    await assertFails(getDoc(doc(db, 'costs/2026-12-22/users/alice')))
  })

  it('unknown top-level collections are denied', async () => {
    const db = env.authenticatedContext('alice').firestore()
    await assertFails(getDoc(doc(db, 'stuff/x')))
    await assertFails(setDoc(doc(db, 'stuff/x'), { a: 1 }))
  })
})
