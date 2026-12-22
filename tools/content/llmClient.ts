// The one place that knows which provider serves Claude. Call sites use
// logical model ids (`claude-opus-5-5`) and `beta.messages.stream`; this
// factory maps ids and applies the provider's refusal fallback, so they never branch.
//
// - bedrock (default): Amazon Bedrock Mantle endpoint, billed to AWS (credits first).
//   Server-side `fallbacks` is not available there, so a refusal is retried
//   client-side by the SDK's `betaRefusalFallbackMiddleware`.
// - anthropic: direct Claude API with the server-side `fallbacks` param.
import Anthropic, { betaRefusalFallbackMiddleware } from '@anthropic-ai/sdk'
import { AnthropicBedrockMantle } from '@anthropic-ai/bedrock-sdk'
import { FALLBACK_BETA, type StreamingClient, type StreamOptions, type StreamParams } from './llm'

export type LlmProvider = 'bedrock' | 'anthropic'

export const DEFAULT_LLM_PROVIDER: LlmProvider = 'bedrock'
export const DEFAULT_AWS_REGION = 'us-east-1'

/**
 * Client-side refusal fallback on Bedrock (logical ids): the model a declined
 * request is retried on. Mirrors the server-side array form.
 */
export const BEDROCK_REFUSAL_FALLBACKS: Record<string, string> = {
  'claude-opus-5-5': 'claude-opus-4-8',
  'claude-sonnet-5-5': 'claude-sonnet-5',
}

/** Parses `LLM_PROVIDER`; empty means the default. */
export function llmProvider(value: string | undefined): LlmProvider {
  const v = (value ?? '').trim().toLowerCase()
  if (!v) return DEFAULT_LLM_PROVIDER
  if (v === 'bedrock' || v === 'anthropic') return v
  throw new Error(`LLM_PROVIDER must be "bedrock" or "anthropic" (got "${value}").`)
}

/** Logical model id for a provider id (`anthropic.claude-opus-5-5` -> `claude-opus-5-5`). */
export function logicalModel(id: string): string {
  return id.startsWith('anthropic.') ? id.slice('anthropic.'.length) : id
}

/** Provider model id for a logical Claude model id. Bedrock ids take an `anthropic.` prefix. */
export function modelId(logical: string, provider: LlmProvider): string {
  const bare = logicalModel(logical)
  return provider === 'bedrock' ? `anthropic.${bare}` : bare
}

/** Extra SDK client options (tests pass a fake `fetch`). */
export interface LlmClientOptions {
  fetch?: typeof fetch
  maxRetries?: number
}

type Env = (name: string) => string | undefined

/** Wraps an SDK client (Anthropic or Bedrock Mantle) for the selected provider. */
export function providerClient(raw: StreamingClient, provider: LlmProvider): StreamingClient {
  if (provider === 'anthropic') {
    return {
      beta: {
        messages: {
          stream: (params, options) =>
            raw.beta.messages.stream({ ...params, model: modelId(params.model, provider) }, options),
        },
      },
    }
  }
  return {
    beta: {
      messages: {
        stream: (params: StreamParams, options?: StreamOptions) => {
          // Server-side fallback is Claude API only: drop it and fall back client-side.
          const { fallbacks: _serverSide, betas, ...rest } = params
          const kept = (betas ?? []).filter((b) => b !== FALLBACK_BETA)
          const fallback = BEDROCK_REFUSAL_FALLBACKS[logicalModel(params.model)]
          const middleware = fallback
            ? [betaRefusalFallbackMiddleware([{ model: modelId(fallback, 'bedrock') }])]
            : undefined
          return raw.beta.messages.stream(
            { ...rest, ...(kept.length ? { betas: kept } : {}), model: modelId(params.model, provider) },
            { ...options, ...(middleware ? { middleware } : {}) },
          )
        },
      },
    },
  }
}

/**
 * Builds the client from env (`LLM_PROVIDER`, `AWS_REGION`, and only the
 * selected provider's credentials). Errors name a missing variable, never a value.
 */
export function createLlmClient(env: Env, opts: LlmClientOptions = {}): StreamingClient {
  const provider = llmProvider(env('LLM_PROVIDER'))
  const need = (name: string) => {
    const v = env(name)
    if (!v) {
      throw new Error(
        `Missing ${name} (needed for LLM_PROVIDER=${provider}). Copy tools/content/.env.example to tools/content/.env and fill it in.`,
      )
    }
    return v
  }
  const raw =
    provider === 'bedrock'
      ? new AnthropicBedrockMantle({
          awsRegion: env('AWS_REGION') || DEFAULT_AWS_REGION,
          awsAccessKey: need('AWS_ACCESS_KEY_ID'),
          awsSecretAccessKey: need('AWS_SECRET_ACCESS_KEY'),
          // Explicit keys only: never pick up a stray bearer token from the environment.
          apiKey: null,
          ...opts,
        })
      : new Anthropic({ apiKey: need('ANTHROPIC_API_KEY'), ...opts })
  return providerClient(raw, provider)
}
