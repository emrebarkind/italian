// The one place that knows which provider serves Claude. Call sites use
// logical model ids (llm/models.ts) and `messages.create`; this factory maps
// ids and builds the provider's client, so they never branch.
//
// Bedrock: the Bedrock Runtime endpoint (InvokeModel) with US cross-region
// inference profiles (`us.anthropic.<model>`); the plain `anthropic.<model>`
// id is refused for on-demand use, and the Bedrock Mantle endpoint does not
// serve these models on the owner's account.
import Anthropic from '@anthropic-ai/sdk'
import { AnthropicBedrock } from '@anthropic-ai/bedrock-sdk'
import type { MessagesClient } from '../chat/summarize.js'
import { bedrockApiVersion, logicalModel } from './models.js'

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

/** Provider model id for a logical Claude model id. Bedrock ids take the `us.anthropic.` inference-profile prefix. */
export function modelId(logical: string, provider: LlmProvider): string {
  const bare = logicalModel(logical)
  return provider === 'bedrock' ? `us.anthropic.${bare}` : bare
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

type CreateParams = { model: string; system?: unknown; output_config?: Record<string, unknown> | null }
type RawCreate = (p: unknown, o?: Record<string, unknown>) => Promise<unknown>

/** True when the API refused the request because of `output_config.format`. */
export function isOutputFormatRejection(e: unknown): boolean {
  const err = e as { status?: number; message?: string }
  return err?.status === 400 && /output_config|output_format|json_schema|\bformat\b/i.test(String(err.message ?? ''))
}

function withSchemaInSystem(system: unknown, schema: unknown): string {
  const rule =
    'Respond with only a JSON object (no prose, no code fence) that matches this JSON schema:\n' +
    JSON.stringify(schema)
  return typeof system === 'string' && system ? `${system}\n\n${rule}` : rule
}

export function createLlmClient(cfg: LlmConfig, opts: LlmClientOptions = {}): MessagesClient {
  const raw: MessagesClient =
    cfg.provider === 'bedrock'
      ? new AnthropicBedrock({
          awsRegion: cfg.awsRegion || DEFAULT_AWS_REGION,
          awsAccessKey: required(cfg, 'AWS_ACCESS_KEY_ID'),
          awsSecretKey: required(cfg, 'AWS_SECRET_ACCESS_KEY'),
          // Explicit keys only: never pick up a stray bearer token from the environment.
          apiKey: null,
          ...opts,
        })
      : new Anthropic({ apiKey: required(cfg, 'ANTHROPIC_API_KEY'), ...opts })
  const send = raw.messages.create.bind(raw.messages) as unknown as RawCreate
  const create = (async (params: CreateParams, options?: Record<string, unknown>) => {
    const logical = logicalModel(params.model)
    const body = { ...params, model: modelId(logical, cfg.provider) }
    if (cfg.provider === 'anthropic') return send(body, options)

    // The SDK sends API version 2026-10-21; Bedrock accepts it only for Claude
    // 4.7 and later, so older models get Bedrock's legacy version. The Bedrock
    // client moves this header into the body's `anthropic_version`.
    const version = bedrockApiVersion(logical)
    const opt = version
      ? { ...options, headers: { ...(options?.headers as object | undefined), 'anthropic-version': version } }
      : options
    try {
      return await send(body, opt)
    } catch (e) {
      const format = params.output_config?.format
      if (!format || !isOutputFormatRejection(e)) throw e
      // Not silent: the reply is still validated by the caller (schema parse).
      console.warn(
        `Bedrock rejected output_config.format for ${logical} (${(e as Error).message}). ` +
          'Retrying once without it; the reply is still validated locally against the schema.',
      )
      const { format: _dropped, ...restConfig } = params.output_config ?? {}
      const retry = {
        ...body,
        system: withSchemaInSystem(params.system, (format as { schema?: unknown }).schema),
        output_config: Object.keys(restConfig).length ? restConfig : undefined,
      }
      return send(retry, opt)
    }
  }) as unknown as MessagesClient['messages']['create']
  return { messages: { create } }
}

/** OpenRouter's id for a logical Claude id (`claude-sonnet-4-6` -> `anthropic/claude-sonnet-4.6`). */
export function openRouterModelId(logical: string): string {
  return `anthropic/${logicalModel(logical).replace(/-(\d+)-(\d+)$/, '-$1.$2')}`
}

/** Capacity refusals (quota, throttling, overload): worth trying elsewhere. */
export function isCapacityError(e: unknown): boolean {
  const err = e as { status?: number; message?: string; name?: string }
  if (err?.status === 429 || err?.status === 529 || err?.status === 503) return true
  return /too many requests|throttl|overloaded|rate.?limit/i.test(`${err?.name ?? ''} ${err?.message ?? ''}`)
}

/**
 * Claude through OpenRouter's Anthropic-compatible Messages API (same
 * request shape, including output_config.format), used as the fallback when
 * Bedrock is out of capacity. Owner decision 2026-12-24: no AWS quota
 * request; OpenRouter absorbs the overflow.
 */
export function createOpenRouterClaude(apiKey: string, opts: LlmClientOptions = {}): MessagesClient {
  const raw = new Anthropic({ apiKey: null, authToken: apiKey, baseURL: 'https://openrouter.ai/api', ...opts })
  const send = raw.messages.create.bind(raw.messages) as unknown as RawCreate
  const create = ((params: CreateParams, options?: Record<string, unknown>) =>
    send({ ...params, model: openRouterModelId(params.model) }, options)) as unknown as MessagesClient['messages']['create']
  return { messages: { create } }
}

/** [primary], and [fallback] when the primary refuses for capacity. */
export function withFallback(primary: MessagesClient, fallback: MessagesClient | null): MessagesClient {
  if (!fallback) return primary
  const create = (async (params: unknown, options?: unknown) => {
    try {
      return await (primary.messages.create as unknown as RawCreate)(params, options as Record<string, unknown>)
    } catch (e) {
      if (!isCapacityError(e)) throw e
      console.warn(`Primary LLM out of capacity (${(e as Error).message}); retrying on OpenRouter.`)
      return (fallback.messages.create as unknown as RawCreate)(params, options as Record<string, unknown>)
    }
  }) as unknown as MessagesClient['messages']['create']
  return { messages: { create } }
}
