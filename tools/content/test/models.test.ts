import { describe, expect, it } from 'vitest'
import { TOKEN_RATES } from '../cost'
import { DRAFT_EFFORT, DRAFT_MODEL } from '../generate-day'
import {
  BEDROCK_LEGACY_API_VERSION,
  bedrockApiVersion,
  claudeModel,
  CURRENT_CLAUDE_MODEL,
  DEFAULT_MODELS,
  MODEL_ENV,
  modelVersion,
  supportsServerSideFallback,
  supportsXhighEffort,
  TARGET_MODELS,
} from '../models'
import { REVIEW_EFFORT, REVIEW_MODEL } from '../review'

describe('claudeModel (one config for every Claude role)', () => {
  it('defaults both roles to Sonnet 4.6 until the 5.6 quota opens', () => {
    expect(CURRENT_CLAUDE_MODEL).toBe('claude-sonnet-4-6')
    expect(claudeModel('draft', {})).toBe('claude-sonnet-4-6')
    expect(claudeModel('review', {})).toBe('claude-sonnet-4-6')
  })

  it('call sites use the resolved roles', () => {
    expect(DRAFT_MODEL).toBe(claudeModel('draft'))
    expect(REVIEW_MODEL).toBe(claudeModel('review'))
  })

  it('documents the 5.6 targets and switches with one env var per role', () => {
    expect(TARGET_MODELS).toEqual({ draft: 'claude-opus-5-6', review: 'claude-sonnet-5-6' })
    expect(MODEL_ENV).toEqual({ draft: 'CLAUDE_MODEL_DRAFT', review: 'CLAUDE_MODEL_REVIEW' })
    expect(claudeModel('draft', { CLAUDE_MODEL_DRAFT: 'claude-opus-5-6' })).toBe('claude-opus-5-6')
    expect(claudeModel('review', { CLAUDE_MODEL_DRAFT: 'claude-opus-5-6' })).toBe('claude-sonnet-4-6')
    expect(claudeModel('review', { CLAUDE_MODEL_REVIEW: 'us.anthropic.claude-sonnet-5-6' })).toBe('claude-sonnet-5-6')
  })

  it('rejects ids that are not Claude model ids', () => {
    expect(() => claudeModel('draft', { CLAUDE_MODEL_DRAFT: 'opus' })).toThrow(/CLAUDE_MODEL_DRAFT/)
  })

  it('every default and target model has a price', () => {
    for (const m of [...Object.values(DEFAULT_MODELS), ...Object.values(TARGET_MODELS)]) {
      expect(TOKEN_RATES[m], m).toBeDefined()
    }
  })

  it('the role efforts are valid on Sonnet 4.6 (no xhigh)', () => {
    expect(DRAFT_EFFORT).not.toBe('xhigh')
    expect(REVIEW_EFFORT).not.toBe('xhigh')
  })
})

describe('model capabilities', () => {
  it('reads the version from the id', () => {
    expect(modelVersion('claude-sonnet-4-6')).toBe(4.6)
    expect(modelVersion('us.anthropic.claude-opus-5-6')).toBe(5.6)
    expect(modelVersion('claude-sonnet-5')).toBe(5)
  })

  it('xhigh effort only from Claude 4.7', () => {
    expect(supportsXhighEffort('claude-sonnet-4-6')).toBe(false)
    expect(supportsXhighEffort('claude-opus-5-6')).toBe(true)
  })

  it('server-side fallbacks only on Claude 5 Opus/Sonnet', () => {
    expect(supportsServerSideFallback('claude-sonnet-4-6')).toBe(false)
    expect(supportsServerSideFallback('claude-opus-5-6')).toBe(true)
    expect(supportsServerSideFallback('claude-sonnet-5-6')).toBe(true)
    expect(supportsServerSideFallback('claude-haiku-5-5')).toBe(false)
  })

  it('pins the legacy Bedrock API version below Claude 4.7 only', () => {
    expect(BEDROCK_LEGACY_API_VERSION).toBe('bedrock-2023-05-31')
    expect(bedrockApiVersion('claude-sonnet-4-6')).toBe('bedrock-2023-05-31')
    expect(bedrockApiVersion('claude-opus-4-7')).toBeUndefined()
    expect(bedrockApiVersion('claude-opus-5-6')).toBeUndefined()
  })
})
