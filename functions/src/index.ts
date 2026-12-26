// Cloud Functions entry point: thin wiring of the chat modules to Firebase.
import { initializeApp } from 'firebase-admin/app'
import { isEntitled } from './billing/entitlement.js'
import { handleRevenueCatEvent } from './billing/revenuecatWebhook.js'
import { getFirestore } from 'firebase-admin/firestore'
import { defineInt, defineSecret, defineString } from 'firebase-functions/params'
import { onCall, onRequest } from 'firebase-functions/v2/https'
import { SanityContentSource } from './chat/content.js'
import {
  chatTurn as chatTurnCore,
  endChat as endChatCore,
  scoreTurnPronunciation as scoreTurnPronunciationCore,
  type ChatTurnDeps,
} from './chat/chatTurn.js'
import { createChatSession as createChatSessionCore } from './chat/createChatSession.js'
import { fetchConversationToken } from './chat/elevenlabs.js'
import { flagMessage as flagMessageCore } from './chat/flagMessage.js'
import { freeChatMinutesPerDay } from './chat/freeChatLimit.js'
import { DEFAULT_MAX_CALL_SECONDS } from './chat/agentConfig.js'
import { handlePostCall } from './chat/postCallWebhook.js'
import { translateLine as translateLineCore } from './chat/translateLine.js'
import { DEFAULT_VOICE_USD_PER_MIN } from './cost/constants.js'
import { ALT_STT_MODEL, speak, speakStream, TTS_USD_PER_CHAR, transcribe } from './voice/openrouter.js'
import { transcribeSpeech as transcribeSpeechCore } from './voice/transcribeSpeech.js'
import { cachedSpeak } from './voice/ttsCache.js'
import { voicePattern as voicePatternCore } from './lesson/voicePattern.js'
import { speakTurn as speakTurnCore } from './voice/speakTurn.js'
import { getAuth } from 'firebase-admin/auth'
import { assessPronunciation, warmUp } from './voice/pronunciation.js'
import { createRateLimit, joinWaitlist as joinWaitlistCore } from './waitlist/joinWaitlist.js'
import { writingFeedback as writingFeedbackCore } from './writing/writingFeedback.js'
import {
  createLlmClient,
  createOpenRouterClaude,
  DEFAULT_AWS_REGION,
  llmProviderFromEnv,
  llmSecretNames,
  withFallback,
} from './llm/client.js'

initializeApp()

/**
 * Which provider serves Claude: `bedrock` (default, billed to AWS credits) or
 * `anthropic` (direct API, fallback). One source only: `LLM_PROVIDER` in
 * functions/.env (or .env.<project>); see functions/.env.example. It is read
 * once at module load, so deploy-time secret binding and runtime use the same
 * value; changing it needs a redeploy. Only that provider's secrets are
 * declared and bound: AWS_ACCESS_KEY_ID + AWS_SECRET_ACCESS_KEY, or ANTHROPIC_API_KEY.
 */
const LLM_PROVIDER = llmProviderFromEnv()
const AWS_REGION = defineString('AWS_REGION', { default: DEFAULT_AWS_REGION })
const LLM_SECRETS = new Map(llmSecretNames(LLM_PROVIDER).map((n) => [n, defineSecret(n)]))
/** OpenRouter key: push-to-talk speech, and Claude when Bedrock is out of capacity. Server-side only. */
const OPENROUTER_API_KEY = defineSecret('OPENROUTER_API_KEY')
const llmSecrets = [...LLM_SECRETS.values(), OPENROUTER_API_KEY]
const llmClient = () =>
  withFallback(
    createLlmClient({
      provider: LLM_PROVIDER,
      awsRegion: AWS_REGION.value(),
      secret: (name) => LLM_SECRETS.get(name)?.value() ?? '',
    }),
    OPENROUTER_API_KEY.value() ? createOpenRouterClaude(OPENROUTER_API_KEY.value()) : null,
  )
const ELEVENLABS_API_KEY = defineSecret('ELEVENLABS_API_KEY')
const REVENUECAT_WEBHOOK_AUTH = defineSecret('REVENUECAT_WEBHOOK_AUTH')

export const revenueCatWebhook = onRequest({ secrets: [REVENUECAT_WEBHOOK_AUTH] }, async (req, res) => {
  const status = await handleRevenueCatEvent(
    { db: getFirestore(), secret: REVENUECAT_WEBHOOK_AUTH.value() },
    { authorization: req.get('Authorization'), event: req.body?.event },
  )
  res.sendStatus(status)
})
const ELEVENLABS_WEBHOOK_SECRET = defineSecret('ELEVENLABS_WEBHOOK_SECRET')
const ELEVENLABS_AGENT_ID = defineString('ELEVENLABS_AGENT_ID')
const SANITY_PROJECT_ID = defineString('SANITY_PROJECT_ID')
const SANITY_DATASET = defineString('SANITY_DATASET', { default: 'production' })
/** Private OpenPronounce Cloud Run URL; empty turns pronunciation scoring off. */
const PRONUNCIATION_URL = defineString('PRONUNCIATION_URL', { default: '' })
const VOICE_USD_PER_MIN = defineString('VOICE_USD_PER_MIN', { default: String(DEFAULT_VOICE_USD_PER_MIN) })
/**
 * Before the Gatto migration:
 * Hard call limit, applied to the ElevenLabs agent as
 * `conversation.max_duration_seconds` when it is created (see
 * chat/agentConfig.ts `giuliaAgentConfig`). Declared here so the deployed
 * value is recorded with the other chat settings (not used at runtime).
 * Now: apply gattoAgentConfig with this ceiling; it also caps each session at runtime.
 */
const MAX_CALL_SECONDS = defineInt('MAX_CALL_SECONDS', { default: DEFAULT_MAX_CALL_SECONDS })

export const createChatSession = onCall({ secrets: [ELEVENLABS_API_KEY] }, (request) => {
  // Wake the pronunciation service before the learner's first turn.
  if (PRONUNCIATION_URL.value()) void warmUp(PRONUNCIATION_URL.value())
  return createChatSessionCore(
    {
      db: getFirestore(),
      content: new SanityContentSource(SANITY_PROJECT_ID.value(), SANITY_DATASET.value()),
      maxCallSeconds: MAX_CALL_SECONDS.value(),
      conversationToken: () => fetchConversationToken(ELEVENLABS_AGENT_ID.value(), ELEVENLABS_API_KEY.value()),
      freeChatMinutesPerDay,
      entitled: async (uid) => isEntitled((await getFirestore().doc(`entitlements/${uid}`).get()).data(), new Date()),
      now: () => new Date(),
    },
    request.auth?.uid,
    request.data,
  )
})

export const flagMessage = onCall((request) =>
  flagMessageCore({ db: getFirestore(), now: () => new Date() }, request.auth?.uid, request.data),
)

export const translateLine = onCall({ secrets: llmSecrets }, (request) =>
  translateLineCore(
    { db: getFirestore(), anthropic: llmClient(), now: () => new Date() },
    request.auth?.uid,
    request.data,
  ),
)

/** Weekly writing feedback: one LLM call per submission (cost logged). */
export const writingFeedback = onCall({ secrets: llmSecrets, timeoutSeconds: 60, invoker: 'public' }, (request) =>
  writingFeedbackCore(
    { db: getFirestore(), anthropic: llmClient(), now: () => new Date() },
    request.auth?.uid,
    request.data,
  ),
)

export const postCallWebhook = onRequest(
  { secrets: [...llmSecrets, ELEVENLABS_WEBHOOK_SECRET], timeoutSeconds: 120 },
  async (req, res) => {
    const voiceRate = Number.parseFloat(VOICE_USD_PER_MIN.value())
    const result = await handlePostCall(
      {
        db: getFirestore(),
        webhookSecret: ELEVENLABS_WEBHOOK_SECRET.value(),
        anthropic: llmClient(),
        voiceUsdPerMin: Number.isFinite(voiceRate) ? voiceRate : DEFAULT_VOICE_USD_PER_MIN,
        now: () => new Date(),
      },
      {
        method: req.method,
        rawBody: req.rawBody?.toString('utf8') ?? '',
        signature: req.get('elevenlabs-signature'),
      },
    )
    res.status(result.status).json(result.body)
  },
)


const chatTurnDeps = (): ChatTurnDeps => ({
  db: getFirestore(),
  anthropic: llmClient(),
  // Haiku is not enabled on Bedrock: the fast turn evaluator uses OpenRouter.
  fastLlm: OPENROUTER_API_KEY.value() ? createOpenRouterClaude(OPENROUTER_API_KEY.value()) : undefined,
  speech: {
    transcribe: (audioBase64, format) => transcribe({ audioBase64, format, apiKey: OPENROUTER_API_KEY.value() }),
    transcribeAlt: (audioBase64, format) =>
      transcribe({ audioBase64, format, apiKey: OPENROUTER_API_KEY.value(), model: ALT_STT_MODEL }),
    pronounce: (audioBase64, format, text) =>
      PRONUNCIATION_URL.value()
        ? assessPronunciation({ url: PRONUNCIATION_URL.value(), audioBase64, format, text })
        : Promise.resolve(null),
    speak: (text) => cachedSpeak({ db: getFirestore(), speak: (t) => speak({ text: t, apiKey: OPENROUTER_API_KEY.value() }) }, text),
  },
  now: () => new Date(),
})

export const chatTurn = onCall({ secrets: llmSecrets, timeoutSeconds: 60, invoker: 'public' }, (request) =>
  chatTurnCore(chatTurnDeps(), request.auth?.uid, request.data),
)

export const endChat = onCall({ secrets: llmSecrets, timeoutSeconds: 120, invoker: 'public' }, (request) =>
  endChatCore(chatTurnDeps(), request.auth?.uid, request.data),
)

export const transcribeSpeech = onCall({ secrets: [OPENROUTER_API_KEY], timeoutSeconds: 60, invoker: 'public' }, (request) =>
  transcribeSpeechCore(
    {
      db: getFirestore(),
      transcribe: (audioBase64, format) => transcribe({ audioBase64, format, apiKey: OPENROUTER_API_KEY.value() }),
      now: () => new Date(),
    },
    request.auth?.uid,
    request.data,
  ),
)

export const scoreTurnPronunciation = onCall({ secrets: llmSecrets, timeoutSeconds: 120, invoker: 'public' }, (request) =>
  scoreTurnPronunciationCore(chatTurnDeps(), request.auth?.uid, request.data),
)

/** Voices one approved lesson pattern through the TTS cache (Say ladder, chunk review, day win). */
export const voicePattern = onCall({ secrets: [OPENROUTER_API_KEY], timeoutSeconds: 30, invoker: 'public' }, (request) =>
  voicePatternCore(
    {
      db: getFirestore(),
      patterns: new SanityContentSource(SANITY_PROJECT_ID.value(), SANITY_DATASET.value()),
      speak: (text) =>
        cachedSpeak({ db: getFirestore(), speak: (t) => speak({ text: t, apiKey: OPENROUTER_API_KEY.value() }) }, text),
      now: () => new Date(),
    },
    request.auth?.uid,
    request.data,
  ),
)

/** Streams Gatto's line as mp3; the app plays it as the first bytes arrive. */
export const speakTurn = onRequest({ secrets: [OPENROUTER_API_KEY], timeoutSeconds: 60, invoker: 'public' }, async (req, res) => {
  await speakTurnCore(
    {
      db: getFirestore(),
      verifyIdToken: async (t) => (await getAuth().verifyIdToken(t)).uid,
      stream: (text) => speakStream({ text, apiKey: OPENROUTER_API_KEY.value() }),
      usdPerChar: TTS_USD_PER_CHAR,
      now: () => new Date(),
    },
    { method: req.method, authorization: req.get('Authorization'), query: req.query as Record<string, unknown> },
    res,
  )
})

const waitlistLimit = createRateLimit({ max: 30, windowMs: 10 * 60_000, now: Date.now })

/** The website's waiting list form (Hosting sends /api/waitlist here). */
export const joinWaitlist = onRequest({ invoker: 'public', maxInstances: 3 }, async (req, res) => {
  const { status, body } = await joinWaitlistCore(
    { db: getFirestore(), now: () => new Date(), allow: waitlistLimit },
    { method: req.method, ip: req.ip ?? '', body: req.body },
  )
  res.set('Cache-Control', 'no-store').status(status).json(body)
})
