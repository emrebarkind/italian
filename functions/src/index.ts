// Cloud Functions entry point: thin wiring of the chat modules to Firebase.
import Anthropic from '@anthropic-ai/sdk'
import { initializeApp } from 'firebase-admin/app'
import { getFirestore } from 'firebase-admin/firestore'
import { defineInt, defineSecret, defineString } from 'firebase-functions/params'
import { onCall, onRequest } from 'firebase-functions/v2/https'
import { SanityContentSource } from './chat/content.js'
import { createChatSession as createChatSessionCore } from './chat/createChatSession.js'
import { fetchConversationToken } from './chat/elevenlabs.js'
import { flagMessage as flagMessageCore } from './chat/flagMessage.js'
import { freeChatMinutesPerDay } from './chat/freeChatLimit.js'
import { DEFAULT_MAX_CALL_SECONDS } from './chat/agentConfig.js'
import { handlePostCall } from './chat/postCallWebhook.js'
import { translateLine as translateLineCore } from './chat/translateLine.js'
import { DEFAULT_VOICE_USD_PER_MIN } from './cost/constants.js'

initializeApp()

const ANTHROPIC_API_KEY = defineSecret('ANTHROPIC_API_KEY')
const ELEVENLABS_API_KEY = defineSecret('ELEVENLABS_API_KEY')
const ELEVENLABS_WEBHOOK_SECRET = defineSecret('ELEVENLABS_WEBHOOK_SECRET')
const ELEVENLABS_AGENT_ID = defineString('ELEVENLABS_AGENT_ID')
const SANITY_PROJECT_ID = defineString('SANITY_PROJECT_ID')
const SANITY_DATASET = defineString('SANITY_DATASET', { default: 'production' })
const VOICE_USD_PER_MIN = defineString('VOICE_USD_PER_MIN', { default: String(DEFAULT_VOICE_USD_PER_MIN) })
/**
 * Hard call limit, applied to the ElevenLabs agent as
 * `conversation.max_duration_seconds` when it is created (see
 * chat/agentConfig.ts `giuliaAgentConfig`). Declared here so the deployed
 * value is recorded with the other chat settings (not used at runtime).
 */
const MAX_CALL_SECONDS = defineInt('MAX_CALL_SECONDS', { default: DEFAULT_MAX_CALL_SECONDS })

export const createChatSession = onCall({ secrets: [ELEVENLABS_API_KEY] }, (request) =>
  createChatSessionCore(
    {
      db: getFirestore(),
      content: new SanityContentSource(SANITY_PROJECT_ID.value(), SANITY_DATASET.value()),
      conversationToken: () => fetchConversationToken(ELEVENLABS_AGENT_ID.value(), ELEVENLABS_API_KEY.value()),
      freeChatMinutesPerDay,
      now: () => new Date(),
    },
    request.auth?.uid,
    request.data,
  ),
)

export const flagMessage = onCall((request) =>
  flagMessageCore({ db: getFirestore(), now: () => new Date() }, request.auth?.uid, request.data),
)

export const translateLine = onCall({ secrets: [ANTHROPIC_API_KEY] }, (request) =>
  translateLineCore(
    { db: getFirestore(), anthropic: new Anthropic({ apiKey: ANTHROPIC_API_KEY.value() }), now: () => new Date() },
    request.auth?.uid,
    request.data,
  ),
)

export const postCallWebhook = onRequest(
  { secrets: [ANTHROPIC_API_KEY, ELEVENLABS_WEBHOOK_SECRET], timeoutSeconds: 120 },
  async (req, res) => {
    const voiceRate = Number.parseFloat(VOICE_USD_PER_MIN.value())
    const result = await handlePostCall(
      {
        db: getFirestore(),
        webhookSecret: ELEVENLABS_WEBHOOK_SECRET.value(),
        anthropic: new Anthropic({ apiKey: ANTHROPIC_API_KEY.value() }),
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
