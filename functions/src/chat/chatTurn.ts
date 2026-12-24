import { HttpsError } from 'firebase-functions/v2/https'
import { FieldValue, Timestamp, type Firestore } from 'firebase-admin/firestore'
import { decideCorrection, type CorrectionAction, type CorrectionDecision, type TurnError } from '../learner/correctionPolicy.js'
import { shouldWrapUp, turnInstruction } from '../learner/turnDirective.js'
import type { CorrectionStyle } from '../learner/director.js'
import { normalizeCefr } from '../learner/level.js'
import { evaluateTurn, TURN_MODEL } from './turnEvaluator.js'
import type { SessionConcept } from './prompt.js'
import { anthropicUsd, costDate } from '../cost/constants.js'
import { logCost, type CostEntry } from '../cost/logCost.js'
import { claudeModel } from '../llm/models.js'
import type { AudioFormat } from '../voice/openrouter.js'
import type { PronunciationResult } from '../voice/pronunciation.js'
import { finishSession } from './postCallWebhook.js'
import { END_MARKER } from './pushToTalk.js'
import type { MessagesClient, TranscriptTurn } from './summarize.js'

/** Logical model for Gatto's replies in push-to-talk chat (see llm/models.ts). */
export const CHAT_MODEL = claudeModel('chat')
/** Learner turns per session; a 5-minute chat needs far fewer. */
export const MAX_USER_TURNS = 40
/** About 2 MB of audio: a minute of speech is well under it. */
export const MAX_AUDIO_BASE64 = 3_000_000
export const MAX_TEXT_CHARS = 500
/** Extra seconds after maxCallSeconds for the last turn in flight. */
export const GRACE_SECONDS = 30
/** Owner rule: a whole turn should stay under 4 s. */
export const TURN_BUDGET_MS = 4000
/** Typical Sonnet reply plus TTS, reserved from the budget. */
export const REPLY_AND_VOICE_MS = 2200
export const MIN_EVAL_BUDGET_MS = 600
export const MAX_EVAL_BUDGET_MS = 1500

const SESSION_ID = /^[A-Za-z0-9_-]{1,128}$/
const FORMATS: readonly AudioFormat[] = ['m4a', 'wav', 'mp3', 'aac', 'webm', 'ogg', 'flac']
/** Claude needs a user message first; Gatto's opener answers this. */
const CHAT_START = '(The chat starts.)'
const UNAVAILABLE = 'Gatto is not reachable right now.'

export interface Speech {
  transcribe(audioBase64: string, format: AudioFormat): Promise<{ text: string; seconds: number; costUsd: number }>
  /** Optional pronunciation scoring of the learner's audio against its transcript (stored, not shown). */
  pronounce?(audioBase64: string, format: AudioFormat, text: string): Promise<PronunciationResult | null>
  /** Optional second ASR, only to measure disagreement (never shown). */
  transcribeAlt?(audioBase64: string, format: AudioFormat): Promise<{ text: string; seconds: number; costUsd: number }>
  speak(text: string): Promise<{ audio: Uint8Array; costUsd: number }>
}

export interface ChatTurnDeps {
  db: Firestore
  anthropic: MessagesClient
  /** Fast model client for the turn evaluator (Haiku via OpenRouter); defaults to [anthropic]. */
  fastLlm?: MessagesClient
  speech: Speech
  now(): Date
}

export interface ChatTurnResult {
  /** What the learner said (null for the opener, '' when nothing was heard). */
  userText: string | null
  replyText: string | null
  /** Gatto's reply as base64 mp3; null when speech failed or there is no reply. */
  replyAudioBase64: string | null
  /** Gatto said goodbye: the app should end the chat. */
  ended: boolean
  /** The live correction the decision matrix chose for this turn, if any. */
  correction?: LiveCorrection | null
  /** Index of the learner's turn, for scoreTurnPronunciation. */
  turn?: number
  /** With `voice: "stream"`: index of Gatto's line to fetch from speakTurn. */
  gattoTurn?: number
}

export interface LiveCorrection {
  action: Exclude<CorrectionAction, 'none'>
  span: string
  corrected: string
  /** Highlight today's rule card. */
  showRuleCard: boolean
}

type Session = FirebaseFirestore.DocumentData

function sessionIdFrom(data: unknown): string {
  const d = (typeof data === 'object' && data !== null ? data : {}) as Record<string, unknown>
  if (typeof d.sessionId !== 'string' || !SESSION_ID.test(d.sessionId)) {
    throw new HttpsError('invalid-argument', 'invalid sessionId.')
  }
  return d.sessionId
}

async function pushToTalkSession(db: Firestore, uid: string, sessionId: string) {
  const ref = db.doc(`users/${uid}/chatSessions/${sessionId}`)
  const snap = await ref.get()
  if (!snap.exists) throw new HttpsError('not-found', 'No such chat.')
  const s = snap.data()!
  if (s.transport !== 'push_to_talk') throw new HttpsError('failed-precondition', 'This chat is a live call.')
  return { ref, s }
}

const turnsOf = (s: Session): TranscriptTurn[] =>
  (Array.isArray(s.turns) ? s.turns : []).filter(
    (t: unknown): t is TranscriptTurn =>
      typeof t === 'object' && t !== null && ((t as TranscriptTurn).role === 'gatto' || (t as TranscriptTurn).role === 'user') && typeof (t as TranscriptTurn).text === 'string',
  )

const elapsedSecs = (s: Session, now: Date): number =>
  s.startedAt instanceof Timestamp ? Math.max(0, (now.getTime() - s.startedAt.toMillis()) / 1000) : 0

/** Claude messages from the turns: user first, alternating, same-role turns merged. */
export function claudeMessages(
  turns: TranscriptTurn[],
  instruction?: string,
): { role: 'user' | 'assistant'; content: string }[] {
  const out: { role: 'user' | 'assistant'; content: string }[] = [{ role: 'user', content: CHAT_START }]
  for (const t of turns) {
    const role = t.role === 'gatto' ? 'assistant' : 'user'
    const last = out[out.length - 1]
    if (last.role === role) last.content = `${last.content}\n${t.text}`
    else out.push({ role, content: t.text })
  }
  // The Director's instruction rides on the newest learner message only.
  const last = out[out.length - 1]
  if (instruction && last.role === 'user') last.content = `${last.content}\n\n<turn_instruction>${instruction}</turn_instruction>`
  return out
}

const toBase64 = (audio: Uint8Array) => Buffer.from(audio).toString('base64')

const asrWords = (s: string) =>
  s
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-z0-9' ]+/g, ' ')
    .split(/\s+/)
    .filter(Boolean)

/** Word error rate of [b] against [a] (0 = same words, 1 = nothing shared). */
export function asrDisagreement(a: string, b: string): number {
  const x = asrWords(a)
  const y = asrWords(b)
  if (!x.length && !y.length) return 0
  const d = Array.from({ length: x.length + 1 }, (_, i) => [i, ...Array(y.length).fill(0)])
  for (let j = 1; j <= y.length; j++) d[0][j] = j
  for (let i = 1; i <= x.length; i++)
    for (let j = 1; j <= y.length; j++)
      d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (x[i - 1] === y[j - 1] ? 0 : 1))
  return Math.min(1, d[x.length][y.length] / Math.max(x.length, y.length))
}

/**
 * One push-to-talk turn: the learner's audio (or typed text) -> verbatim
 * transcript -> Gatto's reply from Claude with the session's stored prompt
 * -> mp3. With no input before the learner has spoken it only voices the
 * opener. Turns are appended in a transaction, so a double submit cannot
 * fork the history. Costs (STT, LLM, TTS) are logged per turn.
 */
export async function chatTurn(deps: ChatTurnDeps, uid: string | undefined, data: unknown): Promise<ChatTurnResult> {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.')
  const turnStarted = Date.now()
  const sessionId = sessionIdFrom(data)
  const d = data as Record<string, unknown>
  const { db } = deps
  const { ref, s } = await pushToTalkSession(db, uid, sessionId)
  if (s.status !== 'started') throw new HttpsError('failed-precondition', 'This chat has ended.')
  const turns = turnsOf(s)

  const profile = await db.doc(`users/${uid}`).get()
  const costCtx = { db, date: costDate(profile.get('timezone') as string | undefined, deps.now()) }
  const log = (entry: CostEntry) => logCost(uid, entry, costCtx)
  const voice = async (text: string): Promise<string | null> => {
    try {
      const r = await deps.speech.speak(text)
      await log({ kind: 'tts_chars', amount: text.length, usd: r.costUsd })
      return toBase64(r.audio)
    } catch (e) {
      console.error('speak failed', sessionId, e)
      return null
    }
  }

  // `voice: "stream"`: reply text only; the app streams the audio from speakTurn.
  const streamVoice = d.voice === 'stream'
  const hasAudio = d.audioBase64 !== undefined && d.audioBase64 !== null
  const hasText = d.text !== undefined && d.text !== null
  if (!hasAudio && !hasText) {
    if (turns.length !== 1 || turns[0].role !== 'gatto') {
      throw new HttpsError('invalid-argument', 'Send audioBase64 or text.')
    }
    if (streamVoice) return { userText: null, replyText: turns[0].text, replyAudioBase64: null, ended: false, gattoTurn: 0 }
    return { userText: null, replyText: turns[0].text, replyAudioBase64: await voice(turns[0].text), ended: false }
  }

  const maxCallSeconds = typeof s.maxCallSeconds === 'number' ? s.maxCallSeconds : 0
  if (elapsedSecs(s, deps.now()) > maxCallSeconds + GRACE_SECONDS) {
    throw new HttpsError('failed-precondition', 'Time is up for this chat.')
  }
  if (turns.filter((t) => t.role === 'user').length >= MAX_USER_TURNS) {
    throw new HttpsError('failed-precondition', 'This chat is long enough. Let\'s wrap up.')
  }

  let userText: string
  let asr: { alt: string; disagreement: number } | null = null
  if (hasAudio) {
    const audio = d.audioBase64
    const format = d.format as AudioFormat
    if (typeof audio !== 'string' || audio.length === 0 || audio.length > MAX_AUDIO_BASE64) {
      throw new HttpsError('invalid-argument', 'Audio is missing or too long.')
    }
    if (!FORMATS.includes(format)) throw new HttpsError('invalid-argument', 'Unsupported audio format.')
    let heard
    const altPromise = deps.speech.transcribeAlt?.(audio, format).catch(() => null) ?? Promise.resolve(null)
    try {
      heard = await deps.speech.transcribe(audio, format)
    } catch (e) {
      console.error('transcribe failed', sessionId, e)
      throw new HttpsError('unavailable', UNAVAILABLE)
    }
    await log({ kind: 'stt_seconds', amount: heard.seconds, usd: heard.costUsd })
    const alt = await altPromise
    if (alt) {
      await log({ kind: 'stt_seconds', amount: alt.seconds, usd: alt.costUsd })
      asr = { alt: alt.text.trim().slice(0, 500), disagreement: asrDisagreement(heard.text, alt.text) }
    }
    userText = heard.text.trim()
    if (!userText) return { userText: '', replyText: null, replyAudioBase64: null, ended: false }
  } else {
    userText = typeof d.text === 'string' ? d.text.trim() : ''
    if (!userText || userText.length > MAX_TEXT_CHARS) {
      throw new HttpsError('invalid-argument', `text must be 1-${MAX_TEXT_CHARS} characters.`)
    }
  }

  const history = [...turns, { role: 'user' as const, text: userText }]
  const concepts = (Array.isArray(s.concepts) ? s.concepts : []) as SessionConcept[]
  const lastGatto = [...turns].reverse().find((t) => t.role === 'gatto')?.text
  const director = (s.director ?? {}) as { correctionStyle?: CorrectionStyle; winCondition?: string }
  const userTurns = history.filter((t) => t.role === 'user').length

  // 1. The fast turn Evaluator runs first, within the latency budget, so the
  //    Director's decision steers what Gatto says (owner rule: turns < 4 s).
  //    If it is late, Gatto follows the previous turn's pending decision and
  //    this one is applied next turn.
  const evalStarted = Date.now()
  const evalPromise = evaluateTurn(deps.fastLlm ?? deps.anthropic, {
    learnerText: userText,
    gattoBefore: lastGatto,
    concepts,
    userTask: director.winCondition ?? (typeof s.userTask === 'string' ? s.userTask : undefined),
    history: history.slice(-6).map((t) => `${t.role === 'gatto' ? 'Gatto' : 'Learner'}: ${t.text}`).join('\n'),
  })
  const budget = Math.max(MIN_EVAL_BUDGET_MS, Math.min(MAX_EVAL_BUDGET_MS, TURN_BUDGET_MS - (Date.now() - turnStarted) - REPLY_AND_VOICE_MS))
  const onTime = await Promise.race([evalPromise, new Promise<null>((r) => setTimeout(() => r(null), budget))])
  const evalMs = Date.now() - evalStarted

  const style = director.correctionStyle ?? 'balanced'
  const cefr = normalizeCefr(s.cefr)
  const earlierTags: string[] = Array.isArray(s.turnErrorTags) ? s.turnErrorTags : []
  const elicitedTags: string[] = Array.isArray(s.elicitedTags) ? s.elicitedTags : []
  const correctionsSoFar = typeof s.liveCorrections === 'number' ? s.liveCorrections : 0
  const decide = (errors: TurnError[]) =>
    decideCorrection({ style, cefr, errors, earlierTags, elicitedTags, correctionsSoFar })
  const pending = (s.pendingCorrection ?? null) as { decision: CorrectionDecision; didYouMean?: string } | null
  // This turn's decision when it came in time; otherwise (or when this turn
  // is clean) the previous turn's late decision, applied now.
  const fresh = onTime ? decide(onTime.errors) : null
  const usePending = (!fresh || fresh.action === 'none') && pending !== null
  const decision: CorrectionDecision = usePending ? pending.decision : (fresh ?? { action: 'none', showRuleCard: false })
  const didYouMean = usePending ? pending.didYouMean : onTime?.didYouMean
  const elapsed = elapsedSecs(s, deps.now())
  const wrapUp = shouldWrapUp({
    taskComplete: onTime?.taskComplete ?? false,
    userTurns,
    elapsedSecs: elapsed,
    maxCallSeconds,
    maxUserTurns: MAX_USER_TURNS,
  })
  const conceptName = concepts.find((c) => c.id === decision.error?.conceptId)?.name
  const instruction = turnInstruction({ decision, wrapUp, conceptName, didYouMean })

  // 2. Gatto phrases the Director's decision.
  const replyStarted = Date.now()
  let res
  try {
    res = await deps.anthropic.messages.create({
      model: CHAT_MODEL,
      max_tokens: 160,
      system: typeof s.systemPrompt === 'string' ? s.systemPrompt : '',
      messages: claudeMessages(history, instruction),
    })
  } catch (e) {
    console.error('chat reply failed', sessionId, e)
    throw new HttpsError('unavailable', UNAVAILABLE)
  }
  const replyMs = Date.now() - replyStarted
  await log({
    kind: 'llm_tokens',
    amount: res.usage.input_tokens + res.usage.output_tokens,
    usd: anthropicUsd(res.usage, CHAT_MODEL),
  })
  const raw = res.content
    .flatMap((b) => (b.type === 'text' ? [b.text] : []))
    .join('')
    .trim()
  // Only the Director ends a chat: a marker Gatto adds on its own is dropped.
  const ended = wrapUp && raw.includes(END_MARKER)
  const replyText = raw.split(END_MARKER).join('').trim() || (ended ? 'Ciao, a presto!' : '')
  if (!replyText) throw new HttpsError('unavailable', UNAVAILABLE)

  // 3. A late evaluation becomes the pending decision for the next turn.
  const turnEval = onTime ?? (await evalPromise)
  if (turnEval.usage) {
    await log({
      kind: 'llm_tokens',
      amount: turnEval.usage.input_tokens + turnEval.usage.output_tokens,
      usd: anthropicUsd(turnEval.usage, TURN_MODEL),
    })
  }
  const late = onTime ? null : decide(turnEval.errors)
  // Only a natural recast still makes sense a turn later; a "Did you mean"
  // or an elicitation about an earlier sentence would confuse the learner.
  const nextPending = late && late.action === 'recast' ? { decision: late, didYouMean: turnEval.didYouMean } : null

  const correction: LiveCorrection | null =
    decision.action === 'none' || !decision.error
      ? null
      : { action: decision.action, span: decision.error.span, corrected: decision.error.corrected, showRuleCard: decision.showRuleCard }

  const voiceStarted = Date.now()
  const replyAudioBase64 = streamVoice ? null : await voice(replyText)
  const timing = { evalMs, replyMs, voiceMs: Date.now() - voiceStarted, totalMs: Date.now() - turnStarted, evalMode: onTime ? 'sequential' : 'deferred' }

  await db.runTransaction(async (tx) => {
    const fresh = await tx.get(ref)
    if (fresh.get('status') !== 'started' || turnsOf(fresh.data() ?? {}).length !== turns.length) {
      throw new HttpsError('aborted', 'This chat moved on. Try again.')
    }
    tx.update(ref, {
      turns: [...history, { role: 'gatto', text: replyText }],
      // Now, not at the end: a chat the app never closes still counts.
      userSpoke: true,
      ...(turnEval.errors.length ? { turnErrorTags: FieldValue.arrayUnion(...turnEval.errors.map((e) => e.tag)) } : {}),
      ...(correction ? { liveCorrections: FieldValue.increment(1) } : {}),
      ...(decision.action === 'elicit' && decision.error ? { elicitedTags: FieldValue.arrayUnion(decision.error.tag) } : {}),
      pendingCorrection: nextPending,
      ...(turnEval.taskComplete ? { taskComplete: true } : {}),
      turnEvals: FieldValue.arrayUnion({
        turn: history.length - 1,
        errors: turnEval.errors,
        intendedMeaningEn: turnEval.intendedMeaningEn,
        isCorrect: turnEval.errors.length === 0,
        taskComplete: turnEval.taskComplete,
        correction,
        wrapUp,
        timing,
        ...(asr ? { asr } : {}),
      }),
    })
  })

  return {
    userText,
    replyText,
    replyAudioBase64,
    ended,
    correction,
    turn: history.length - 1,
    ...(streamVoice ? { gattoTurn: history.length } : {}),
  }
}

/**
 * Pronunciation of one learner turn (owner rule: v1 never stores learner
 * audio). The app sends the turn's audio right after the turn, it is scored
 * in memory and only the scores are kept (`pronunciation.turns`). Scores are
 * stored for validation, never shown. Never throws for scoring failures.
 */
export async function scoreTurnPronunciation(
  deps: ChatTurnDeps,
  uid: string | undefined,
  data: unknown,
): Promise<{ scored: boolean }> {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.')
  const sessionId = sessionIdFrom(data)
  const d = data as Record<string, unknown>
  const turn = d.turn
  const audio = d.audioBase64
  const format = d.format as AudioFormat
  if (!Number.isInteger(turn) || (turn as number) < 0) throw new HttpsError('invalid-argument', 'invalid turn.')
  if (typeof audio !== 'string' || !audio || audio.length > MAX_AUDIO_BASE64) {
    throw new HttpsError('invalid-argument', 'Audio is missing or too long.')
  }
  if (!FORMATS.includes(format)) throw new HttpsError('invalid-argument', 'Unsupported audio format.')
  const { ref, s } = await pushToTalkSession(deps.db, uid, sessionId)
  const said = turnsOf(s)[turn as number]
  if (!said || said.role !== 'user') throw new HttpsError('failed-precondition', 'No such learner turn.')
  const scored = deps.speech.pronounce ? await deps.speech.pronounce(audio, format, said.text).catch(() => null) : null
  if (!scored) return { scored: false }
  await ref.update({ 'pronunciation.turns': FieldValue.arrayUnion({ turn, ...scored }) })
  return { scored: true }
}

/**
 * Ends a push-to-talk chat: the turns become the transcript and the real
 * elapsed time (capped at the session limit) counts as chat minutes. Speech
 * and LLM costs were logged per turn, so no extra voice cost is added.
 * Idempotent: an already ended session returns its status.
 */
export async function endChat(
  deps: ChatTurnDeps,
  uid: string | undefined,
  data: unknown,
): Promise<{ status: string }> {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.')
  const sessionId = sessionIdFrom(data)
  const { s } = await pushToTalkSession(deps.db, uid, sessionId)
  if (s.status !== 'started') return { status: String(s.status) }
  const maxCallSeconds = typeof s.maxCallSeconds === 'number' ? s.maxCallSeconds : 0
  const durationSecs = Math.round(Math.min(elapsedSecs(s, deps.now()), maxCallSeconds + GRACE_SECONDS))
  const transcript = turnsOf(s)
  await finishSession(deps, { uid, sessionId, transcript, durationSecs, voiceUsd: 0, conversationId: null })
  const after = await deps.db.doc(`users/${uid}/chatSessions/${sessionId}`).get()
  return { status: String(after.get('status')) }
}
