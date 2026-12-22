// Settings to apply when the ElevenLabs `giulia` agent is created (deferred
// until the owner approves Giulia's voice). Field names follow the official
// JS SDK 2.86.0 serialization types: ConversationConfigInput
// (`conversation.max_duration_seconds`, `text_only`),
// AgentPlatformSettingsRequestModel.overrides ->
// ConversationInitiationClientDataConfigInput.conversation_config_override ->
// ConversationConfigClientOverrideConfigInput {conversation, agent, tts, ...}.
//
// Rules:
// - Hard call limit: `max_duration_seconds` = MAX_CALL_SECONDS (param,
//   default 300). The 2-3 minute target in the prompt is only a goal.
// - Client overrides: only `conversation.text_only` (keyboard mode). The
//   prompt, first message, language, voice and max duration are NOT
//   overridable, so a client cannot change Giulia's instructions or extend a
//   call. Dynamic variables need no override permission; they fill the
//   placeholders below.
// - The `end_call` system tool is enabled so Giulia can hang up when done.
// - The post-call transcription webhook points at `postCallWebhook`.
import { DYNAMIC_VARIABLE_NAMES, FIRST_MESSAGE_TEMPLATE, PROMPT_VERSION, SYSTEM_PROMPT_TEMPLATE } from './prompt.js'

export const DEFAULT_MAX_CALL_SECONDS = 300

export function giuliaAgentConfig(maxCallSeconds: number = DEFAULT_MAX_CALL_SECONDS) {
  return {
    name: 'giulia',
    tags: [PROMPT_VERSION],
    conversation_config: {
      conversation: { max_duration_seconds: maxCallSeconds, text_only: false },
      agent: {
        first_message: FIRST_MESSAGE_TEMPLATE,
        prompt: { prompt: SYSTEM_PROMPT_TEMPLATE },
        dynamic_variables: {
          dynamic_variable_placeholders: Object.fromEntries(DYNAMIC_VARIABLE_NAMES.map((n) => [n, ''])),
        },
      },
    },
    platform_settings: {
      overrides: {
        conversation_config_override: {
          conversation: { text_only: true, max_duration_seconds: false },
          agent: { first_message: false, language: false, prompt: { prompt: false } },
          tts: { voice_id: false },
        },
        custom_llm_extra_body: false,
      },
    },
  }
}
