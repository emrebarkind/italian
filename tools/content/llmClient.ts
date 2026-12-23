// The one place that knows which provider serves Claude. Call sites use
// logical model ids (models.ts) and `beta.messages.stream`; this factory maps
// ids and applies the provider's request rules, so they never branch.
//
// - bedrock (default): Amazon Bedrock Runtime endpoint (InvokeModel) with US
//   cross-region inference profiles (`us.anthropic.<model>`), billed to AWS
//   (credits first). Server-side `fallbacks` is not available there; a refusal
//   is retried client-side only for models listed in BEDROCK_REFUSAL_FALLBACKS
//   (none today), otherwise it stops with a clear RefusalError.
// - anthropic: direct Claude API, with server-side `fallbacks` where the model
//   takes it (llm.ts decides).
import Anthropic, { betaRefusalFallbackMiddleware } from '@anthropic-ai/sdk'
import { AnthropicBedrock } from '@anthropic-ai/bedrock-sdk'
import type { BetaMessage } from '@anthropic-ai/sdk/resources/beta/messages/messages'
import { FALLBACK_BETA, type StreamingClient, type StreamOptions, type StreamParams } from './llm'
import { bedrockApiVersion, logicalModel } from './models'

export { logicalModel } from './models'

export type LlmProvider = 'bedrock' | 'anthropic'

export const DEFAULT_LLM_PROVIDER: LlmProvider = 'bedrock'
export const DEFAULT_AWS_REGION = 'us-east-1'

/**
 * Client-side refusal fallback on Bedrock (logical ids): the model a declined
 * request is retried on. Empty on purpose: the account can call only Claude
 * Sonnet 4.6 today, so a refusal stops with a clear RefusalError instead of
 * retrying on a model that would answer 403. Add entries (e.g.
 * 'claude-opus-5-6': 'claude-opus-4-8') only once the target is callable.
 */
export const BEDROCK_REFUSAL_FALLBACKS: Record<string, string> = {}

/** Parses `LLM_PROVIDER`; empty means the default. */
export function llmProvider(value: string | undefined): LlmProvider {
  const v = (value ?? '').trim().toLowerCase()
  if (!v) return DEFAULT_LLM_PROVIDER
  if (v === 'bedrock' || v === 'anthropic') return v
  throw new Error(`LLM_PROVIDER must be "bedrock" or "anthropic" (got "${value}").`)
}

/** Provider model id for a logical Claude model id. Bedrock ids take the `us.anthropic.` inference-profile prefix. */
export function modelId(logical: string, provider: LlmProvider): string {
  const bare = logicalModel(logical)
  return provider === 'bedrock' ? `us.anthropic.${bare}` : bare
}

/** Extra SDK client options (tests pass a fake `fetch`). */
export interface LlmClientOptions {
  fetch?: typeof fetch
  maxRetries?: number
}

type Env = (name: string) => string | undefined

/** True when the API refused the request because of `output_config.format`. */
export function isOutputFormatRejection(e: unknown): boolean {
  const err = e as { status?: number; message?: string }
  return err?.status === 400 && /output_config|output_format|json_schema|\bformat\b/i.test(String(err.message ?? ''))
}

function withSchemaInSystem(system: StreamParams['system'], schema: unknown): string {
  const rule =
    'Respond with only a JSON object (no prose, no code fence) that matches this JSON schema:\n' +
    JSON.stringify(schema)
  return typeof system === 'string' && system ? `${system}\n\n${rule}` : rule
}

type Stream = ReturnType<StreamingClient['beta']['messages']['stream']>

/** Wraps an SDK client (Anthropic or Bedrock Runtime) for the selected provider. */
export function providerClient(
  raw: StreamingClient,
  provider: LlmProvider,
  refusalFallbacks: Record<string, string> = BEDROCK_REFUSAL_FALLBACKS,
): StreamingClient {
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
        stream: (params: StreamParams, options?: StreamOptions): Stream => {
          const logical = logicalModel(params.model)
          // Server-side fallback is Claude API only: drop it (and fall back client-side if configured).
          const { fallbacks: _serverSide, betas, ...rest } = params
          const kept = (betas ?? []).filter((b) => b !== FALLBACK_BETA)
          const fallback = refusalFallbacks[logical]
          const middleware = fallback
            ? [betaRefusalFallbackMiddleware([{ model: modelId(fallback, 'bedrock') }])]
            : undefined
          // The SDK sends API version 2026-10-21; Bedrock accepts it only for
          // Claude 4.7 and later, so older models get Bedrock's legacy version.
          // The Bedrock client moves this header into the body's `anthropic_version`.
          const version = bedrockApiVersion(logical)
          const opts: StreamOptions = {
            ...options,
            ...(middleware ? { middleware } : {}),
            ...(version
              ? {
                  headers: {
                    ...(options?.headers as Record<string, string> | undefined),
                    'anthropic-version': version,
                  },
                }
              : {}),
          }
          const req: StreamParams = {
            ...rest,
            ...(kept.length ? { betas: kept } : {}),
            model: modelId(logical, provider),
          }
          const first = raw.beta.messages.stream(req, opts)
          const format = params.output_config?.format
          if (!format) return first
          // If Bedrock refuses `output_config.format` for this model, retry once
          // without it. Not silent: we warn, and llm.ts still validates the reply
          // against the schema locally (with its own one retry).
          let current: Stream = first
          return {
            get currentMessage(): BetaMessage | undefined {
              return current.currentMessage
            },
            async finalMessage(): Promise<BetaMessage> {
              try {
                return await first.finalMessage()
              } catch (e) {
                if (!isOutputFormatRejection(e)) throw e
                console.warn(
                  `Bedrock rejected output_config.format for ${logical} (${(e as Error).message}). ` +
                    'Retrying once without it; the reply is still validated locally against the schema.',
                )
                const { format: _dropped, ...restConfig } = params.output_config ?? {}
                current = raw.beta.messages.stream(
                  {
                    ...req,
                    system: withSchemaInSystem(params.system, (format as { schema?: unknown }).schema),
                    ...(Object.keys(restConfig).length ? { output_config: restConfig } : { output_config: undefined }),
                  },
                  opts,
                )
                return current.finalMessage()
              }
            },
          }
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
      ? new AnthropicBedrock({
          awsRegion: env('AWS_REGION') || DEFAULT_AWS_REGION,
          awsAccessKey: need('AWS_ACCESS_KEY_ID'),
          awsSecretKey: need('AWS_SECRET_ACCESS_KEY'),
          // Explicit keys only: never pick up a stray bearer token from the environment.
          apiKey: null,
          ...opts,
        })
      : new Anthropic({ apiKey: need('ANTHROPIC_API_KEY'), ...opts })
  return providerClient(raw, provider)
}
