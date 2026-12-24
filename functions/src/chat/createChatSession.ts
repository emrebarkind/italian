import { HttpsError } from 'firebase-functions/v2/https'
import { FieldValue, type Firestore } from 'firebase-admin/firestore'
import { costDate } from '../cost/constants.js'
import { freeChatLimitFor } from '../billing/entitlement.js'
import { DEFAULT_MAX_CALL_SECONDS } from './agentConfig.js'
import { maxCallSecondsFor } from './sessionLimits.js'
import { directLesson } from '../learner/director.js'
import { normalizeCefr } from '../learner/level.js'
import { masteryFromDoc } from './postCallWebhook.js'
import type { ContentSource } from './content.js'
import { PUSH_TO_TALK_ADDENDUM } from './pushToTalk.js'
import {
  FIRST_MESSAGE_TEMPLATE,
  PROMPT_VERSION,
  SYSTEM_PROMPT_TEMPLATE,
  buildDynamicVariables,
  renderTemplate,
  sessionTargetWords,
  type DynamicVariables,
  type TargetWord,
} from './prompt.js'

export interface CreateChatSessionDeps {
  db: Firestore
  content: ContentSource
  /** ElevenLabs WebRTC conversation token for the Gatto agent. */
  conversationToken(): Promise<{ token: string; conversationId?: string }>
  freeChatMinutesPerDay(): Promise<number>
  entitled(uid: string): Promise<boolean>
  maxCallSeconds?: number
  now(): Date
}

/**
 * `voice_agent`: live ElevenLabs call (needs a conversation token).
 * `push_to_talk`: the learner holds to talk; each turn goes through the
 * `chatTurn` callable (OpenRouter speech + Claude), so no token is needed.
 */
export type ChatTransport = 'voice_agent' | 'push_to_talk'

export interface CreateChatSessionResult {
  maxCallSeconds: number
  /** Null for push_to_talk. */
  conversationToken: string | null
  /** Gatto's opening line (push_to_talk; the voice agent says it itself). */
  firstMessage?: string
  sessionId: string
  dynamicVariables: DynamicVariables
}

const DAY_ID = /^[a-z0-9-]+-\d+$/
const WORD_ID = /^w_[a-z0-9_]+$/
/** Auto ids only; a reserved id like `__x__` would make Firestore throw. */
const SESSION_ID = /^[A-Za-z0-9]{1,128}$/
const MEMORY_LIMIT = 10

/** Attempts at a scene not yet played, per (user, day, local date). */
export const UNPLAYED_ATTEMPTS_PER_DAY = 3
/** Replays of played scenes per local date: per account, or per scene when entitled. */
export const REPLAYS_PER_DAY = 3
/** How often one attempt may go on in a new session after a dropped connection. */
export const CONTINUATIONS_PER_ATTEMPT = 2

export const DAILY_LIMIT_MESSAGE = "You've played this a lot today. Talk with Gatto, or come back tomorrow."
export const FREE_LIMIT_MESSAGE = "Today's free chat minutes are used up."

/** True once the day's scene step is done (`use`, or `chat` in older days). */
export function sceneDone(doneSteps: unknown): boolean {
  return Array.isArray(doneSteps) && (doneSteps.includes('use') || doneSteps.includes('chat'))
}

/** True when free chat is not allowed: today's minutes reached the limit. */
export function isFreeChatCapped(usedMinutes: number, limitMinutes: number): boolean {
  return usedMinutes >= limitMinutes
}

/** The attempt a session belongs to: its first session, and what that session replays. */
interface Attempt {
  sessionId: string
  replay: boolean
}

/**
 * Takes one of the continuations of the attempt behind [sessionId], the scene
 * session the app says dropped. Null, and nothing is written, unless it is
 * the user's own session of the same scene and date, still `started`, the
 * learner spoke in it, and the attempt has a continuation left. The count is
 * kept on the attempt's first session, in a transaction, so calls at the same
 * time cannot share one.
 */
async function claimContinuation(
  db: Firestore,
  uid: string,
  { sessionId, dayId, localDate }: { sessionId: unknown; dayId: string; localDate: string },
): Promise<Attempt | null> {
  if (typeof sessionId !== 'string' || !SESSION_ID.test(sessionId)) return null
  const sessions = db.collection(`users/${uid}/chatSessions`)
  return db.runTransaction(async (tx) => {
    const dropped = await tx.get(sessions.doc(sessionId))
    const s = dropped.data()
    if (
      s?.mode !== 'daily' ||
      s.dayId !== dayId ||
      s.localDate !== localDate ||
      s.status !== 'started' ||
      s.userSpoke !== true
    ) {
      return null
    }
    const first = typeof s.continuesAttempt === 'string' ? await tx.get(sessions.doc(s.continuesAttempt)) : dropped
    const used = Number(first.get('continuations') ?? 0)
    if (!first.exists || used >= CONTINUATIONS_PER_ATTEMPT) return null
    tx.update(first.ref, { continuations: used + 1 })
    return { sessionId: first.id, replay: first.get('replay') === true }
  })
}

/**
 * Creates `users/{uid}/chatSessions/{id}` (status "started") and returns the
 * token plus the dynamic variables the client must pass at session start.
 * Free mode is capped by minutes per day (user's timezone). Daily mode never
 * uses free minutes; it counts today's sessions in which the learner spoke
 * (`userSpoke`, set by the first chatTurn or the post-call webhook). A scene
 * not yet played allows UNPLAYED_ATTEMPTS_PER_DAY of them. A played scene
 * allows REPLAYS_PER_DAY replays (`replay`), counted across all scenes, or
 * per scene for entitled users. A scene that goes on after a dropped
 * connection (`continuesSessionId`, see [claimContinuation]) is the same
 * attempt: it is not checked against the limit and not counted again.
 * Fails closed without a conversation id.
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
  const transport = d.transport ?? 'voice_agent'
  if (transport !== 'voice_agent' && transport !== 'push_to_talk') {
    throw new HttpsError('invalid-argument', 'transport must be voice_agent or push_to_talk.')
  }
  const focusWordId = d.focusWordId
  if (focusWordId !== undefined && focusWordId !== null && (typeof focusWordId !== 'string' || !WORD_ID.test(focusWordId))) {
    throw new HttpsError('invalid-argument', 'invalid focusWordId.')
  }

  const { db } = deps
  const profileSnap = await db.doc(`users/${uid}`).get()
  if (!profileSnap.exists) throw new HttpsError('failed-precondition', 'Finish onboarding first.')
  const p = profileSnap.data()!

  // "Today" in the learner's timezone (UTC if unknown), for both limits.
  const localDate = costDate(p.timezone as string | undefined, deps.now())
  const entitled = await deps.entitled(uid)
  if (mode === 'free') {
    const limit = freeChatLimitFor(entitled, await deps.freeChatMinutesPerDay())
    const usage = await db.doc(`costs/${localDate}/users/${uid}`).get()
    const used = Number(usage.get('freeChatMinutes') ?? 0)
    if (isFreeChatCapped(used, limit)) throw new HttpsError('resource-exhausted', FREE_LIMIT_MESSAGE)
  }

  // Before the limits, so a scene that cannot be loaded uses up nothing.
  const scenario = mode === 'daily' ? await deps.content.dailyScenario(dayId as string) : null
  if (mode === 'daily' && !scenario) throw new HttpsError('not-found', 'No approved chat for this day.')

  // Daily mode never uses free minutes, but scenes are limited so they cannot
  // become unlimited free chat.
  let replay = false
  const continued =
    mode === 'daily'
      ? await claimContinuation(db, uid, { sessionId: d.continuesSessionId, dayId: dayId as string, localDate })
      : null
  if (continued) {
    replay = continued.replay
  } else if (mode === 'daily') {
    const day = await db.doc(`users/${uid}/days/${dayId as string}`).get()
    replay = sceneDone(day.get('doneSteps'))
    // Equality filters only, so no composite index is needed.
    let spoken = db
      .collection(`users/${uid}/chatSessions`)
      .where('localDate', '==', localDate)
      .where('mode', '==', 'daily')
      .where('userSpoke', '==', true)
      .where('replay', '==', replay)
    if (!replay || entitled) spoken = spoken.where('dayId', '==', dayId)
    const limit = replay ? REPLAYS_PER_DAY : UNPLAYED_ATTEMPTS_PER_DAY
    // A continuation belongs to an attempt that is already in the list.
    const attempts = (await spoken.select('continuesAttempt').get()).docs.filter((s) => !s.get('continuesAttempt'))
    if (attempts.length >= limit) throw new HttpsError('resource-exhausted', DAILY_LIMIT_MESSAGE)
  }

  let focusWord: TargetWord | null = null
  if (typeof focusWordId === 'string') focusWord = await deps.content.word(focusWordId)

  const memSnap = await db
    .collection(`users/${uid}/memories`)
    .orderBy('createdAt', 'desc')
    .limit(MEMORY_LIMIT)
    .get()
  const memories = memSnap.docs.map((m) => m.get('fact')).filter((f): f is string => typeof f === 'string')

  // Recent chat corrections, newest session first (Gatto remembers what the
  // learner finds hard).
  const recentSnap = await db
    .collection(`users/${uid}/chatSessions`)
    .orderBy('startedAt', 'desc')
    .limit(10)
    .get()
  const recentMistakes = recentSnap.docs.flatMap((d) => {
    const corrections = d.get('summary.corrections')
    return Array.isArray(corrections)
      ? corrections.filter(
          (c): c is { said: string; better: string } => typeof c?.said === 'string' && typeof c?.better === 'string',
        )
      : []
  })

  // Director (D2): today's choices from the student model.
  const cefr = normalizeCefr(p.measuredLevel)
  const masterySnap = await db.collection(`users/${uid}/concept_mastery`).limit(200).get()
  const plan = directLesson({
    cefr,
    dayConcepts: scenario?.concepts ?? [],
    mastery: masterySnap.docs.map((d) => ({ ...masteryFromDoc(d.id, d.data(), deps.now()), name: d.get('name') })),
    userTask: scenario?.userTask,
    now: deps.now(),
  })

  const ref = db.collection(`users/${uid}/chatSessions`).doc()
  const dynamicVariables = buildDynamicVariables({
    uid,
    sessionId: ref.id,
    profile: {
      name: typeof p.name === 'string' ? p.name : 'friend',
      measuredLevel: cefr,
      interests: Array.isArray(p.interests) ? p.interests.filter((i): i is string => typeof i === 'string') : [],
    },
    scenario,
    focusWord,
    memories,
    learningGoal: typeof p.goal === 'string' ? p.goal : undefined,
    recentMistakes,
    plan,
  })

  const ceiling = deps.maxCallSeconds ?? DEFAULT_MAX_CALL_SECONDS
  if (!Number.isInteger(ceiling) || ceiling <= 0) {
    throw new HttpsError('unavailable', 'Gatto is not reachable right now.')
  }
  const maxCallSeconds = Math.min(ceiling, maxCallSecondsFor(mode, entitled))

  const sessionBase = {
    status: 'started',
    maxCallSeconds,
    mode,
    dayId: mode === 'daily' ? dayId : null,
    focusWordId: typeof focusWordId === 'string' ? focusWordId : null,
    startedAt: FieldValue.serverTimestamp(),
    localDate,
    // Set on the first learner turn; counts toward the daily scene limits.
    userSpoke: false,
    replay,
    ...(continued ? { continuesAttempt: continued.sessionId } : {}),
    ...(scenario ? { userTask: scenario.userTask } : {}),
    targetWords: sessionTargetWords({ scenario, focusWord }),
    concepts: scenario?.concepts ?? [],
    director: plan,
    cefr,
    promptVersion: PROMPT_VERSION,
  }

  if (transport === 'push_to_talk') {
    const firstMessage = renderTemplate(FIRST_MESSAGE_TEMPLATE, dynamicVariables)
    await ref.set({
      ...sessionBase,
      transport,
      conversationId: null,
      systemPrompt: renderTemplate(SYSTEM_PROMPT_TEMPLATE + PUSH_TO_TALK_ADDENDUM, dynamicVariables),
      turns: [{ role: 'gatto', text: firstMessage }],
    })
    return { conversationToken: null, sessionId: ref.id, dynamicVariables, maxCallSeconds, firstMessage }
  }

  let token: { token: string; conversationId?: string }
  try {
    token = await deps.conversationToken()
  } catch {
    throw new HttpsError('unavailable', 'Gatto is not reachable right now.')
  }
  // Fail closed: without the conversation id the webhook cannot be bound to
  // this session, so do not create one.
  if (!token.conversationId) throw new HttpsError('unavailable', 'Gatto is not reachable right now.')

  await ref.set({ ...sessionBase, transport, conversationId: token.conversationId })

  return { conversationToken: token.token, sessionId: ref.id, dynamicVariables, maxCallSeconds }
}
