// Which Claude model serves each role in the functions. The one place to
// change models: call sites import SUMMARY_MODEL / TRANSLATE_MODEL, which
// resolve here.
//
// Today every role runs on Claude Sonnet 4.6: on the owner's AWS account the
// Claude 5.x models still have a quota of 0. Once the 5.6 quota opens, set
// CLAUDE_MODEL_SUMMARY / CLAUDE_MODEL_TRANSLATE / CLAUDE_MODEL_CHAT / CLAUDE_MODEL_WRITING in functions/.env to the ids
// in TARGET_MODELS and redeploy (see docs/aws-bedrock-setup.md).

export type ClaudeRole = 'summary' | 'translate' | 'chat' | 'writingFeedback'

/** The model every role uses until the Claude 5.6 quota opens. */
export const CURRENT_CLAUDE_MODEL = 'claude-sonnet-4-6'

/** Defaults per role. */
export const DEFAULT_MODELS: Record<ClaudeRole, string> = {
  summary: CURRENT_CLAUDE_MODEL,
  translate: CURRENT_CLAUDE_MODEL,
  chat: CURRENT_CLAUDE_MODEL,
  writingFeedback: CURRENT_CLAUDE_MODEL,
}

/** Where each role goes once Claude 5.6 is available on the account. */
export const TARGET_MODELS: Record<ClaudeRole, string> = {
  summary: 'claude-sonnet-5-6',
  translate: 'claude-sonnet-5-6',
  chat: 'claude-sonnet-5-6',
  writingFeedback: 'claude-sonnet-5-6',
}

/** The env var (functions/.env) that overrides each role's model. */
export const MODEL_ENV: Record<ClaudeRole, string> = {
  summary: 'CLAUDE_MODEL_SUMMARY',
  translate: 'CLAUDE_MODEL_TRANSLATE',
  chat: 'CLAUDE_MODEL_CHAT',
  writingFeedback: 'CLAUDE_MODEL_WRITING',
}

const LOGICAL_ID = /^claude-[a-z]+-\d+(?:-\d+)?$/

/** Logical id for a provider id (`us.anthropic.claude-sonnet-4-6` -> `claude-sonnet-4-6`). */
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
