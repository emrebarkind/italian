import { describe, expect, it } from 'vitest'
import {
  BEDROCK_LEGACY_API_VERSION,
  CURRENT_CLAUDE_MODEL,
  MODEL_ENV,
  TARGET_MODELS,
  bedrockApiVersion,
  claudeModel,
  modelVersion,
} from '../../src/llm/models.js'
import { SUMMARY_MODEL } from '../../src/chat/summarize.js'
import { TRANSLATE_MODEL } from '../../src/chat/translateLine.js'

describe('claudeModel (one config for every Claude role)', () => {
  it('defaults every role to Sonnet 4.6 until the 5.6 quota opens', () => {
    expect(CURRENT_CLAUDE_MODEL).toBe('claude-sonnet-4-6')
    expect(claudeModel('summary', {})).toBe('claude-sonnet-4-6')
    expect(claudeModel('translate', {})).toBe('claude-sonnet-4-6')
  })

  it('call sites use the resolved roles', () => {
    expect(SUMMARY_MODEL).toBe(claudeModel('summary'))
    expect(TRANSLATE_MODEL).toBe(claudeModel('translate'))
  })

  it('documents the 5.6 target and switches with one env var per role', () => {
    expect(TARGET_MODELS).toEqual({
      summary: 'claude-sonnet-5-6',
      translate: 'claude-sonnet-5-6',
      chat: 'claude-sonnet-5-6',
      writingFeedback: 'claude-sonnet-5-6',
    })
    expect(MODEL_ENV).toEqual({
      summary: 'CLAUDE_MODEL_SUMMARY',
      translate: 'CLAUDE_MODEL_TRANSLATE',
      chat: 'CLAUDE_MODEL_CHAT',
      writingFeedback: 'CLAUDE_MODEL_WRITING',
    })
    expect(claudeModel('summary', { CLAUDE_MODEL_SUMMARY: 'claude-sonnet-5-6' })).toBe('claude-sonnet-5-6')
    expect(claudeModel('translate', { CLAUDE_MODEL_SUMMARY: 'claude-sonnet-5-6' })).toBe('claude-sonnet-4-6')
    expect(claudeModel('summary', { CLAUDE_MODEL_SUMMARY: '  ' })).toBe('claude-sonnet-4-6')
  })

  it('accepts provider ids but stores the logical id', () => {
    expect(claudeModel('summary', { CLAUDE_MODEL_SUMMARY: 'us.anthropic.claude-sonnet-5-6' })).toBe(
      'claude-sonnet-5-6',
    )
  })

  it('rejects ids that are not Claude model ids', () => {
    expect(() => claudeModel('summary', { CLAUDE_MODEL_SUMMARY: 'gpt-4o' })).toThrow(/CLAUDE_MODEL_SUMMARY/)
  })
})

describe('modelVersion / bedrockApiVersion', () => {
  it('reads the version from the id', () => {
    expect(modelVersion('claude-sonnet-4-6')).toBe(4.6)
    expect(modelVersion('claude-opus-4-8')).toBe(4.8)
    expect(modelVersion('claude-sonnet-5-6')).toBe(5.6)
    expect(modelVersion('claude-opus-5')).toBe(5)
  })

  it('pins the legacy Bedrock API version for models below 4.7 only', () => {
    expect(BEDROCK_LEGACY_API_VERSION).toBe('bedrock-2023-05-31')
    expect(bedrockApiVersion('claude-sonnet-4-6')).toBe('bedrock-2023-05-31')
    expect(bedrockApiVersion('claude-opus-4-7')).toBeUndefined()
    expect(bedrockApiVersion('claude-sonnet-5-6')).toBeUndefined()
  })
})
