import { HttpsError } from 'firebase-functions/v2/https'
import type { Firestore } from 'firebase-admin/firestore'

export interface FlagMessageDeps {
  db: Firestore
  now(): Date
}

const SESSION_ID = /^[A-Za-z0-9_-]{1,128}$/

/**
 * Stores a learner's report of one of Giulia's replies in `flags/{id}` for
 * editor review. `messageIndex` is the bubble's position in the app's chat;
 * `text` is the reply as shown (the call is usually still live, so the
 * server transcript does not exist yet).
 */
export async function flagMessage(
  deps: FlagMessageDeps,
  uid: string | undefined,
  data: unknown,
): Promise<{ flagId: string }> {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.')
  const d = (typeof data === 'object' && data !== null ? data : {}) as Record<string, unknown>
  const { sessionId, messageIndex, note, text } = d
  if (typeof sessionId !== 'string' || !SESSION_ID.test(sessionId)) {
    throw new HttpsError('invalid-argument', 'invalid sessionId.')
  }
  if (typeof messageIndex !== 'number' || !Number.isInteger(messageIndex) || messageIndex < 0 || messageIndex > 10_000) {
    throw new HttpsError('invalid-argument', 'invalid messageIndex.')
  }
  if (note !== undefined && note !== null && (typeof note !== 'string' || note.length > 2000)) {
    throw new HttpsError('invalid-argument', 'note is too long.')
  }
  if (text !== undefined && text !== null && (typeof text !== 'string' || text.length > 5000)) {
    throw new HttpsError('invalid-argument', 'text is too long.')
  }
  const session = await deps.db.doc(`users/${uid}/chatSessions/${sessionId}`).get()
  if (!session.exists) throw new HttpsError('not-found', 'No such chat.')
  const ref = deps.db.collection('flags').doc()
  await ref.set({
    uid,
    sessionId,
    messageIndex,
    text: typeof text === 'string' ? text : null,
    note: typeof note === 'string' ? note : null,
    mode: session.get('mode') ?? null,
    dayId: session.get('dayId') ?? null,
    promptVersion: session.get('promptVersion') ?? null,
    status: 'open',
    createdAt: deps.now(),
  })
  return { flagId: ref.id }
}
