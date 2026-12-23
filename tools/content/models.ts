// Which Claude model serves each role in the content generator, and what each
// model's request may contain. The one place to change models: call sites
// import DRAFT_MODEL / REVIEW_MODEL, which resolve here.
//
// Today both roles run on Claude Sonnet 4.6: on the owner's AWS account the
// Claude 5.x models still have a quota of 0. Once the 5.6 quota opens, set
// CLAUDE_MODEL_DRAFT / CLAUDE_MODEL_REVIEW in tools/content/.env to the ids in
// TARGET_MODELS (see docs/aws-bedrock-setup.md).
import './loadEnv'

export type ClaudeRole = 'draft' | 'review'

/** The model every role uses until the Claude 5.6 quota opens. */
export const CURRENT_CLAUDE_MODEL = 'claude-sonnet-4-6'

/** Defaults per role. */
export const DEFAULT_MODELS: Record<ClaudeRole, string> = {
  draft: CURRENT_CLAUDE_MODEL,
  review: CURRENT_CLAUDE_MODEL,
}

/** Where each role goes once Claude 5.6 is available on the account. */
export const TARGET_MODELS: Record<ClaudeRole, string> = {
  draft: 'claude-opus-5-6',
  review: 'claude-sonnet-5-6',
}

/** The env var (tools/content/.env) that overrides each role's model. */
export const MODEL_ENV: Record<ClaudeRole, string> = {
  draft: 'CLAUDE_MODEL_DRAFT',
  review: 'CLAUDE_MODEL_REVIEW',
}

const LOGICAL_ID = /^claude-[a-z]+-\d+(?:-\d+)?$/

/** Logical model id for a provider id (`us.anthropic.claude-opus-5-6` -> `claude-opus-5-6`). */
export function logicalModel(id: string): string {
  return id.trim().replace(/^(?:(?:us|global|eu|apac)\.)?anthropic\./, '')
}

/** The logical model id for a role: the env override, else the default. */
export function claudeModel(role: ClaudeRole, env: Record<string, string | undefined> = process.env): string {
  const raw = (env[MODEL_ENV[role]] ?? '').trim()
  if (!raw) return DEFAULT_MODELS[role]
  const id = logicalModel(raw)
  if (!LOGICAL_ID.test(id)) {
    throw new Error(`${MODEL_ENV[role]} must be a Claude model id such as "${TARGET_MODELS[role]}" (got "${raw}").`)
  }
  return id
}

/** Model generation as a number (`claude-sonnet-4-6` -> 4.6, `claude-opus-5` -> 5). */
export function modelVersion(model: string): number {
  const m = /-(\d+)(?:-(\d+))?$/.exec(logicalModel(model))
  if (!m) return Number.NaN
  return Number(m[2] ? `${m[1]}.${m[2]}` : m[1])
}

/** `xhigh` effort arrived with Claude Opus 4.7; Sonnet 4.6 takes low/medium/high/max. */
export function supportsXhighEffort(model: string): boolean {
  return modelVersion(model) >= 4.7
}

/**
 * Server-side refusal fallback (`fallbacks`, Claude API only) exists for the
 * Claude 5 Opus/Sonnet/Fable models. Sonnet 4.6 does not take it.
 */
export function supportsServerSideFallback(model: string): boolean {
  return modelVersion(model) >= 5 && !logicalModel(model).startsWith('claude-haiku-')
}

/**
 * Bedrock's body field `anthropic_version` for models below Claude 4.7. The
 * SDK (1.x) sends API version 2026-10-21, which Bedrock accepts only for
 * Claude 4.7 and later.
 */
export const BEDROCK_LEGACY_API_VERSION = 'bedrock-2023-05-31'

/** The API version to force on Bedrock for this model, or undefined for the SDK default. */
export function bedrockApiVersion(model: string): string | undefined {
  return modelVersion(model) < 4.7 ? BEDROCK_LEGACY_API_VERSION : undefined
}
