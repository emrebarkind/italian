import { HttpsError } from 'firebase-functions/v2/https'
import { FieldValue, type Firestore } from 'firebase-admin/firestore'
import { costDate } from '../cost/constants.js'
import type { ContentSource } from './content.js'
import {
  PROMPT_VERSION,
  buildDynamicVariables,
  sessionTargetWords,
  type DynamicVariables,
  type TargetWord,
} from './prompt.js'

export interface CreateChatSessionDeps {
  db: Firestore
  content: ContentSource
  /** ElevenLabs WebRTC conversation token for the Giulia agent. */
  conversationToken(): Promise<{ token: string; conversationId?: string }>
  freeChatMinutesPerDay(): Promise<number>
  now(): Date
}

export interface CreateChatSessionResult {
  conversationToken: string
  sessionId: string
  dynamicVariables: DynamicVariables
}

const DAY_ID = /^[a-z0-9-]+-\d+$/
const WORD_ID = /^w_[a-z0-9_]+$/
const MEMORY_LIMIT = 10

/** True when free chat is not allowed: today's minutes reached the limit. */
export function isFreeChatCapped(usedMinutes: number, limitMinutes: number): boolean {
  return usedMinutes >= limitMinutes
}

/**
 * Creates `users/{uid}/chatSessions/{id}` (status "started") and returns the
 * token plus the dynamic variables the client must pass at session start.
 * Free mode is capped per day (user's timezone); daily mode never is.
 */
export async function createChatSession(
  deps: CreateChatSessionDeps,
  uid: string | undefined,
  data: unknown,
): Promise<CreateChatSessionResult> {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.')
  const d = (typeof data === 'object' && data !== null ? data : {}) as Record<string, unknown>
  const mode = d.mode
  if (mode !== 'daily' && mode !== 'free') throw new HttpsError('invalid-argument', 'mode must be daily or free.')
  const dayId = d.dayId
  if (mode === 'daily' && (typeof dayId !== 'string' || !DAY_ID.test(dayId))) {
    throw new HttpsError('invalid-argument', 'daily mode needs a valid dayId.')
  }
  const focusWordId = d.focusWordId
  if (focusWordId !== undefined && focusWordId !== null && (typeof focusWordId !== 'string' || !WORD_ID.test(focusWordId))) {
    throw new HttpsError('invalid-argument', 'invalid focusWordId.')
  }

  const { db } = deps
  const profileSnap = await db.doc(`users/${uid}`).get()
  if (!profileSnap.exists) throw new HttpsError('failed-precondition', 'Finish onboarding first.')
  const p = profileSnap.data()!

  if (mode === 'free') {
    const limit = await deps.freeChatMinutesPerDay()
    const date = costDate(p.timezone as string | undefined, deps.now())
    const usage = await db.doc(`costs/${date}/users/${uid}`).get()
    const used = Number(usage.get('freeChatMinutes') ?? 0)
    if (isFreeChatCapped(used, limit)) {
      throw new HttpsError('resource-exhausted', "Today's free chat minutes are used up.")
    }
  }

  const scenario = mode === 'daily' ? await deps.content.dailyScenario(dayId as string) : null
  if (mode === 'daily' && !scenario) throw new HttpsError('not-found', 'No approved chat for this day.')
  let focusWord: TargetWord | null = null
  if (typeof focusWordId === 'string') focusWord = await deps.content.word(focusWordId)

  const memSnap = await db
    .collection(`users/${uid}/memories`)
    .orderBy('createdAt', 'desc')
    .limit(MEMORY_LIMIT)
    .get()
  const memories = memSnap.docs.map((m) => m.get('fact')).filter((f): f is string => typeof f === 'string')

  const ref = db.collection(`users/${uid}/chatSessions`).doc()
  const dynamicVariables = buildDynamicVariables({
    uid,
    sessionId: ref.id,
    profile: {
      name: typeof p.name === 'string' ? p.name : 'friend',
      measuredLevel: typeof p.measuredLevel === 'string' ? p.measuredLevel : 'A0',
      interests: Array.isArray(p.interests) ? p.interests.filter((i): i is string => typeof i === 'string') : [],
    },
    scenario,
    focusWord,
    memories,
  })

  let token: { token: string; conversationId?: string }
  try {
    token = await deps.conversationToken()
  } catch {
    throw new HttpsError('unavailable', 'Giulia is not reachable right now.')
  }

  await ref.set({
    status: 'started',
    mode,
    dayId: mode === 'daily' ? dayId : null,
    focusWordId: typeof focusWordId === 'string' ? focusWordId : null,
    startedAt: FieldValue.serverTimestamp(),
    conversationId: token.conversationId ?? null,
    targetWords: sessionTargetWords({ scenario, focusWord }),
    promptVersion: PROMPT_VERSION,
  })

  return { conversationToken: token.token, sessionId: ref.id, dynamicVariables }
}
