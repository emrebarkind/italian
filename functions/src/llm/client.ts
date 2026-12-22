// The one place that knows which provider serves Claude. Call sites use
// logical model ids (`claude-opus-5-5`) and `messages.create`; this factory
// maps ids and builds the provider's client, so they never branch.
import Anthropic from '@anthropic-ai/sdk'
import { AnthropicBedrockMantle } from '@anthropic-ai/bedrock-sdk'
import type { MessagesClient } from '../chat/summarize.js'

/** `bedrock` (default): Amazon Bedrock, billed to AWS credits. `anthropic`: direct Claude API (fallback). */
export type LlmProvider = 'bedrock' | 'anthropic'

export const DEFAULT_LLM_PROVIDER: LlmProvider = 'bedrock'
export const DEFAULT_AWS_REGION = 'us-east-1'

/** Parses `LLM_PROVIDER`; empty means the default. */
export function llmProvider(value: string | undefined): LlmProvider {
  const v = (value ?? '').trim().toLowerCase()
  if (!v) return DEFAULT_LLM_PROVIDER
  if (v === 'bedrock' || v === 'anthropic') return v
  throw new Error(`LLM_PROVIDER must be "bedrock" or "anthropic" (got "${value}").`)
}

/**
 * The provider for this deployment, from `process.env.LLM_PROVIDER`. That env
 * var is the only source: set it in `functions/.env` (or `.env.<project>`).
 * The Firebase CLI loads that file at deploy time (secret binding) and at
 * runtime, so both agree; changing it needs a redeploy.
 */
export function llmProviderFromEnv(env: Record<string, string | undefined> = process.env): LlmProvider {
  return llmProvider(env.LLM_PROVIDER)
}

/** Provider model id for a logical Claude model id. Bedrock ids take an `anthropic.` prefix. */
export function modelId(logical: string, provider: LlmProvider): string {
  const bare = logical.startsWith('anthropic.') ? logical.slice('anthropic.'.length) : logical
  return provider === 'bedrock' ? `anthropic.${bare}` : bare
}

/** Secret names the selected provider needs (only these are bound to functions). */
export function llmSecretNames(provider: LlmProvider): string[] {
  return provider === 'bedrock' ? ['AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY'] : ['ANTHROPIC_API_KEY']
}

export interface LlmConfig {
  provider: LlmProvider
  awsRegion: string
  /** Reads a bound secret by name; only the selected provider's names are read. */
  secret(name: string): string
}

/** Extra SDK client options (tests pass a fake `fetch`). */
export interface LlmClientOptions {
  fetch?: typeof fetch
  maxRetries?: number
}

function required(cfg: LlmConfig, name: string): string {
  const v = cfg.secret(name)
  // Name only, never the value.
  if (!v) throw new Error(`Missing secret ${name} for LLM_PROVIDER=${cfg.provider}.`)
  return v
}

export function createLlmClient(cfg: LlmConfig, opts: LlmClientOptions = {}): MessagesClient {
  const raw: MessagesClient =
    cfg.provider === 'bedrock'
      ? new AnthropicBedrockMantle({
          awsRegion: cfg.awsRegion || DEFAULT_AWS_REGION,
          awsAccessKey: required(cfg, 'AWS_ACCESS_KEY_ID'),
          awsSecretAccessKey: required(cfg, 'AWS_SECRET_ACCESS_KEY'),
          // Explicit keys only: never pick up a stray bearer token from the environment.
          apiKey: null,
          ...opts,
        })
      : new Anthropic({ apiKey: required(cfg, 'ANTHROPIC_API_KEY'), ...opts })
  const create = ((params: { model: string }, options?: unknown) =>
    (raw.messages.create as (p: unknown, o?: unknown) => unknown)(
      { ...params, model: modelId(params.model, cfg.provider) },
      options,
    )) as unknown as MessagesClient['messages']['create']
  return { messages: { create } }
}
