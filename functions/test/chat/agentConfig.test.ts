import { describe, expect, it } from 'vitest'
import { DEFAULT_MAX_CALL_SECONDS, gattoAgentConfig } from '../../src/chat/agentConfig.js'
import { DYNAMIC_VARIABLE_NAMES, SYSTEM_PROMPT_TEMPLATE } from '../../src/chat/prompt.js'

describe('gattoAgentConfig', () => {
  it('hard-limits call length to MAX_CALL_SECONDS (default 300)', () => {
    expect(DEFAULT_MAX_CALL_SECONDS).toBe(300)
    expect(gattoAgentConfig().name).toBe('gatto')
    expect(gattoAgentConfig().conversation_config.conversation.max_duration_seconds).toBe(300)
    expect(gattoAgentConfig(240).conversation_config.conversation.max_duration_seconds).toBe(240)
  })

  it('lets clients override text_only only, never prompt, first message or duration', () => {
    const o = gattoAgentConfig().platform_settings.overrides.conversation_config_override
    expect(o.conversation).toEqual({ text_only: true, max_duration_seconds: false })
    expect(o.agent).toEqual({ first_message: false, language: false, prompt: { prompt: false } })
    expect(o.tts).toEqual({ voice_id: false })
  })

  it('carries the versioned prompt and every dynamic variable placeholder', () => {
    const a = gattoAgentConfig().conversation_config.agent
    expect(a.prompt.prompt).toBe(SYSTEM_PROMPT_TEMPLATE)
    expect(Object.keys(a.dynamic_variables.dynamic_variable_placeholders)).toEqual([...DYNAMIC_VARIABLE_NAMES])
  })
})
