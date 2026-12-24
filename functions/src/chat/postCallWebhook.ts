import { createHash } from 'node:crypto'
import { FieldValue, type Firestore } from 'firebase-admin/firestore'
import { anthropicUsd, costDate, voiceUsd } from '../cost/constants.js'
import { costIncrements, costRef, logCost } from '../cost/logCost.js'
import { newMastery, updateMastery, type Mastery } from '../learner/mastery.js'
import type { SessionConcept, TargetWord } from './prompt.js'
import { verifyElevenLabsSignature } from './signature.js'
import { SUMMARY_MODEL, summarize, type MessagesClient, type TranscriptTurn } from './summarize.js'

export interface PostCallDeps {
  db: Firestore
  webhookSecret: string
  anthropic: MessagesClient
  voiceUsdPerMin: number
  now(): Date
}

export interface PostCallRequest {
  method: string
  rawBody: string
  signature: string | undefined
}

export interface PostCallResponse {
  status: number
  body: Record<string, unknown>
}

const reply = (status: number, body: Record<string, unknown>): PostCallResponse => ({ status, body })

/** ElevenLabs transcript entries -> our turns; drops tool-only turns. */
export function normalizeTranscript(raw: unknown): TranscriptTurn[] {
  if (!Array.isArray(raw)) return []
  const out: TranscriptTurn[] = []
  for (const t of raw) {
    if (typeof t !== 'object' || t === null) continue
    const { role, message } = t as Record<string, unknown>
    if (typeof message !== 'string' || !message.trim()) continue
    if (role === 'agent') out.push({ role: 'gatto', text: message.trim() })
    else if (role === 'user') out.push({ role: 'user', text: message.trim() })
  }
  return out
}

/** "Empty": the learner never said (or typed) anything. */
export const isEmptyTranscript = (t: TranscriptTurn[]) => !t.some((x) => x.role === 'user')

const num = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) && v > 0 ? v : 0)

/**
 * ElevenLabs post-call webhook. Verifies the signature, binds the call to a
 * `started` session via the dynamic variables we issued (`user_id`,
 * `session_id`, and the conversation id when known), claims it exactly once
 * (so retries never double-log cost or duplicate cards/memories), logs the
 * voice cost, then summarizes and writes summary, cards and memories.
 */
export async function handlePostCall(deps: PostCallDeps, req: PostCallRequest): Promise<PostCallResponse> {
  if (req.method !== 'POST') return reply(405, { error: 'method not allowed' })
  if (!verifyElevenLabsSignature(req.rawBody, req.signature, deps.webhookSecret, deps.now().getTime())) {
    return reply(401, { error: 'invalid signature' })
  }
  let event: Record<string, any>
  try {
    event = JSON.parse(req.rawBody)
  } catch {
    return reply(400, { error: 'invalid json' })
  }
  if (event?.type !== 'post_call_transcription') return reply(200, { ignored: event?.type ?? 'unknown' })

  const data = (event.data ?? {}) as Record<string, any>
  const dv = (data.conversation_initiation_client_data?.dynamic_variables ?? {}) as Record<string, unknown>
  const uid = dv.user_id
  const sessionId = dv.session_id
  if (typeof uid !== 'string' || typeof sessionId !== 'string' || !uid || !sessionId || uid.includes('/') || sessionId.includes('/')) {
    // Not one of our sessions (e.g. a test call from the dashboard). Answer
    // 200 so ElevenLabs does not count it as a failing webhook.
    return reply(200, { ignored: true })
  }

  const durationSecs = num(data.metadata?.call_duration_secs)
  const llmPriceUsd = num(data.metadata?.charging?.llm_price)
  return finishSession(deps, {
    uid,
    sessionId,
    transcript: normalizeTranscript(data.transcript),
    durationSecs,
    voiceUsd: voiceUsd({ durationSecs, usdPerMin: deps.voiceUsdPerMin, llmPriceUsd }),
    conversationId: typeof data.conversation_id === 'string' ? data.conversation_id : null,
  })
}

export interface FinishSessionDeps {
  db: Firestore
  anthropic: MessagesClient
  now(): Date
}

export interface FinishSessionInput {
  uid: string
  sessionId: string
  transcript: TranscriptTurn[]
  durationSecs: number
  /** Voice cost still to log for the whole call (0 when it was logged per turn). */
  voiceUsd: number
  conversationId: string | null
}

/**
 * Ends a `started` session exactly once: stores the transcript, logs the
 * voice minutes (free minutes for free mode), then summarizes and writes
 * summary, cards and memories. Shared by the ElevenLabs webhook and the
 * push-to-talk `endChat` callable.
 */
export async function finishSession(deps: FinishSessionDeps, input: FinishSessionInput): Promise<PostCallResponse> {
  const { db } = deps
  const { uid, sessionId, transcript, durationSecs, conversationId } = input
  const sessionRef = db.doc(`users/${uid}/chatSessions/${sessionId}`)
  const empty = isEmptyTranscript(transcript)

  const profile = await db.doc(`users/${uid}`).get()
  const date = costDate(profile.get('timezone') as string | undefined, deps.now())
  const minutes = durationSecs / 60
  const voiceCost = { kind: 'voice_minutes' as const, amount: minutes, usd: input.voiceUsd }

  // Claim: started -> ended/empty exactly once, together with the voice
  // cost, so neither a retry nor a crash after the claim loses or repeats it.
  const claim = await db.runTransaction(async (tx) => {
    const snap = await tx.get(sessionRef)
    if (!snap.exists) return { kind: 'missing' as const }
    const s = snap.data()!
    if (s.conversationId && conversationId && s.conversationId !== conversationId) return { kind: 'missing' as const }
    if (s.status !== 'started') return { kind: 'done' as const }
    tx.update(sessionRef, {
      status: empty ? 'empty' : 'ended',
      endedAt: FieldValue.serverTimestamp(),
      conversationId: conversationId ?? s.conversationId ?? null,
      durationSecs,
      transcript,
      userSpoke: !empty,
      ...(empty ? { summary: null } : {}),
    })
    tx.set(costRef(db, date, uid), costIncrements(voiceCost, s.mode === 'free' ? minutes : undefined), { merge: true })
    return {
      kind: 'claimed' as const,
      userTask: typeof s.userTask === 'string' ? s.userTask : undefined,
      targetWords: (Array.isArray(s.targetWords) ? s.targetWords : []) as TargetWord[],
      concepts: (Array.isArray(s.concepts) ? s.concepts : []) as SessionConcept[],
    }
  })
  if (claim.kind === 'missing') {
    // Signed by ElevenLabs but not bound to a session of ours (deleted, or a
    // conversation id that does not match). Answer 200 so ElevenLabs does not
    // retry or disable the webhook; log it for investigation.
    console.warn('post-call webhook for unknown or mismatched session', { uid, sessionId, conversationId })
    return reply(200, { ignored: true })
  }
  if (claim.kind === 'done') return reply(200, { ignored: 'already processed' })

  if (empty) return reply(200, { status: 'empty' })

  let result
  try {
    result = await summarize(deps.anthropic, {
      transcript,
      targetWords: claim.targetWords,
      userTask: claim.userTask,
      concepts: claim.concepts,
    })
  } catch (e) {
    console.error('summarize failed', sessionId, e)
    await sessionRef.update({ summary: null, summaryError: 'request_failed' })
    return reply(200, { status: 'ended', summary: false })
  }
  if (result.usage) {
    await logCost(
      uid,
      { kind: 'llm_tokens', amount: result.usage.input_tokens + result.usage.output_tokens, usd: anthropicUsd(result.usage, SUMMARY_MODEL) },
      { db, date },
    )
  }
  const summary = result.summary
  if (!summary) {
    await sessionRef.update({ summary: null, summaryError: 'invalid_or_refused' })
    return reply(200, { status: 'ended', summary: false })
  }

  const byId = new Map(claim.targetWords.map((w) => [w.id, w]))
  const cardIds = [...new Set(summary.corrections.flatMap((c) => (c.wordId ? [c.wordId] : [])))]
  // Corrections that are not about one word become pattern cards: front is
  // the better sentence, back the learner's own words.
  const patterns = new Map<string, { front: string; back: string }>()
  for (const c of summary.corrections) {
    if (!c.wordId) patterns.set(patternCardId(c.better), { front: c.better.trim(), back: c.said.trim() })
  }
  const now = deps.now()
  await db.runTransaction(async (tx) => {
    const cardRefs = cardIds.map((id) => db.doc(`users/${uid}/cards/${id}`))
    const existing = cardRefs.length ? await tx.getAll(...cardRefs) : []
    const patternIds = [...patterns.keys()]
    const patternRefs = patternIds.map((id) => db.doc(`users/${uid}/cards/${id}`))
    const existingPatterns = patternRefs.length ? await tx.getAll(...patternRefs) : []
    // Student model (D1): replay this chat's concept evidence in order.
    const conceptIds = [...new Set(summary.conceptUpdates.map((u) => u.conceptId))]
    const masteryRefs = conceptIds.map((id) => db.doc(`users/${uid}/concept_mastery/${id}`))
    const masterySnaps = masteryRefs.length ? await tx.getAll(...masteryRefs) : []
    // Every correction counts as an error on its card (adaptive review puts
    // frequent mistakes first); an existing schedule is never reset. A new
    // card is written in the SM-2 shape (0 reps, interval 0): the app reads
    // it as a new FSRS card and writes the FSRS fields on its first review.
    existing.forEach((snap, i) => {
      if (snap.exists) {
        tx.update(cardRefs[i], { errors: FieldValue.increment(1) })
        return
      }
      tx.set(cardRefs[i], {
        errors: 1,
        cardId: cardIds[i],
        ease: 2.5,
        intervalDays: 0,
        repetitions: 0,
        due: now,
        source: 'chat',
      })
    })
    existingPatterns.forEach((snap, i) => {
      if (snap.exists) {
        tx.update(patternRefs[i], { errors: FieldValue.increment(1) })
        return
      }
      tx.set(patternRefs[i], {
        errors: 1,
        cardId: patternIds[i],
        kind: 'pattern',
        ...patterns.get(patternIds[i])!,
        ease: 2.5,
        intervalDays: 0,
        repetitions: 0,
        due: now,
        source: 'chat',
      })
    })
    masterySnaps.forEach((snap, i) => {
      let m: Mastery = snap.exists ? masteryFromDoc(conceptIds[i], snap.data()!, now) : newMastery(conceptIds[i], now)
      for (const u of summary.conceptUpdates.filter((x) => x.conceptId === conceptIds[i])) {
        m = updateMastery(m, { outcome: u.outcome, errorTag: u.errorTag }, now)
      }
      const name = claim.concepts.find((c) => c.id === conceptIds[i])?.name
      tx.set(masteryRefs[i], { ...m, ...(name ? { name } : {}), lastSessionId: sessionId })
    })
    // Ordered evidence log: the input for BKT calibration (Phase 4).
    summary.conceptUpdates.forEach((u, i) => {
      tx.set(db.collection(`users/${uid}/concept_evidence`).doc(), {
        conceptId: u.conceptId,
        outcome: u.outcome,
        ...(u.errorTag ? { errorTag: u.errorTag } : {}),
        sessionId,
        order: i,
        at: now,
      })
    })
    for (const fact of summary.memories) {
      tx.set(db.collection(`users/${uid}/memories`).doc(), {
        fact,
        createdAt: FieldValue.serverTimestamp(),
        sourceSessionId: sessionId,
      })
    }
    tx.update(sessionRef, {
      summary: {
        usedWordIds: summary.usedWordIds,
        usedWords: summary.usedWordIds.flatMap((id) => {
          const w = byId.get(id)
          return w ? [{ id: w.id, italian: w.italian, english: w.english }] : []
        }),
        corrections: summary.corrections,
        score: summary.score,
        scoreReason: summary.scoreReason,
        savedPhrases: summary.savedPhrases,
        errors: summary.errors,
        primaryError: summary.primaryError,
        conceptUpdates: summary.conceptUpdates,
      },
    })
  })
  return reply(200, { status: 'ended', summary: true })
}

/** A stored concept_mastery document as a [Mastery]; bad fields fall back to the prior. */
export function masteryFromDoc(conceptId: string, d: FirebaseFirestore.DocumentData, now: Date): Mastery {
  const base = newMastery(conceptId, now)
  const n = (v: unknown, f: number) => (typeof v === 'number' && Number.isFinite(v) ? v : f)
  const date = (v: unknown, f: Date) => (v && typeof (v as { toDate?: unknown }).toDate === 'function' ? (v as { toDate(): Date }).toDate() : f)
  return {
    conceptId,
    pKnown: n(d.pKnown, base.pKnown),
    attempts: n(d.attempts, 0),
    correct: n(d.correct, 0),
    errors: n(d.errors, 0),
    stabilityDays: n(d.stabilityDays, base.stabilityDays),
    due: date(d.due, now),
    recentErrorTags: Array.isArray(d.recentErrorTags) ? d.recentErrorTags.filter((t: unknown) => typeof t === 'string') : [],
    updatedAt: date(d.updatedAt, now),
  }
}

/** Stable card id for a corrected sentence: the same correction is one card. */
export function patternCardId(better: string): string {
  return `p_${createHash('sha1').update(better.trim()).digest('hex').slice(0, 12)}`
}
