// One structured-output Claude call: streaming, stop_reason handling,
// refusal fallback, and one retry on invalid output. The provider (Bedrock or
// the Claude API) is chosen in llmClient.ts; this file does not branch on it.
import type Anthropic from '@anthropic-ai/sdk'
import { BetaFallbackState } from '@anthropic-ai/sdk'
import type { AnthropicBedrock } from '@anthropic-ai/bedrock-sdk'
import type { BetaMessage, MessageCreateParamsStreaming } from '@anthropic-ai/sdk/resources/beta/messages/messages'
import type { CostMeter } from './cost'
import { supportsServerSideFallback, supportsXhighEffort } from './models'
import type { Parsed } from './schema'

/**
 * Server-side refusal fallback (Claude API, Claude 5 models only): the API
 * re-runs a declined request on the model Anthropic recommends. Not sent for
 * Sonnet 4.6. On Bedrock, llmClient.ts drops it (client-side fallback only
 * where configured).
 */
export const FALLBACK_BETA = 'server-side-fallback-2026-07-01'

export type StreamParams = Omit<MessageCreateParamsStreaming, 'stream'>

/** Request options we pass: the refusal-fallback pin (and, on Bedrock, the fallback middleware). */
export type StreamOptions = Parameters<Anthropic['beta']['messages']['stream']>[1]

/** The slice of the Anthropic client we use; tests pass the real SDK client with a fake fetch. */
export interface StreamingClient {
  beta: {
    messages: {
      stream(
        params: StreamParams,
        options?: StreamOptions,
      ): { finalMessage(): Promise<BetaMessage>; readonly currentMessage?: BetaMessage | undefined }
    }
  }
}

// Compile-time check that both real SDK clients satisfy the slice.
export const _clientFits = (c: Anthropic): StreamingClient => c
export const _bedrockClientFits = (c: AnthropicBedrock): StreamingClient => c

export class RefusalError extends Error {
  constructor(label: string, category: string | null | undefined, fallbackRan: boolean) {
    super(
      `${label}: the model declined this request (refusal${category ? `, category "${category}"` : ''})` +
        (fallbackRan ? ', and the fallback model declined too.' : '; no fallback model was available for it.') +
        ' Nothing was written. Rephrase the plan entry (theme, words, chat task) and run again.',
    )
    this.name = 'RefusalError'
  }
}

export class TruncatedError extends Error {
  constructor(label: string, maxTokens: number) {
    super(`${label}: output hit max_tokens (${maxTokens}) and is incomplete. Nothing was written.`)
    this.name = 'TruncatedError'
  }
}

export class InvalidOutputError extends Error {
  constructor(
    label: string,
    readonly errors: string[],
  ) {
    super(`${label}: output failed validation twice. Nothing was written.\n${errors.map((e) => `  - ${e}`).join('\n')}`)
    this.name = 'InvalidOutputError'
  }
}

export interface StructuredCall<T> {
  label: string
  model: string
  effort: 'low' | 'medium' | 'high' | 'xhigh' | 'max'
  maxTokens: number
  system: string
  user: string
  /** JSON schema for `output_config.format`. Validation is local (`parse`). */
  schema: Record<string, unknown>
  parse: (text: string) => Parsed<T>
}

function retryPrompt(user: string, previous: string, errors: string[]): string {
  return `${user}

<previous_attempt>
${previous}
</previous_attempt>

<validation_errors>
${errors.map((e) => `- ${e}`).join('\n')}
</validation_errors>

Your previous attempt (above) failed these validation checks. Return the complete corrected JSON, fixing every error and keeping everything else.`
}

function fallbackRan(res: BetaMessage): boolean {
  return (
    (res.usage.iterations ?? []).some((i) => i.type === 'fallback_message') ||
    res.content.some((b) => b.type === 'fallback')
  )
}

/** Runs the call; on invalid output retries once with the errors appended, then throws. */
export async function callStructured<T>(client: StreamingClient, meter: CostMeter, call: StructuredCall<T>): Promise<T> {
  if (call.effort === 'xhigh' && !supportsXhighEffort(call.model)) {
    throw new Error(`${call.label}: effort "xhigh" is not available on ${call.model} (use low, medium, high or max).`)
  }
  const fallback: Pick<StreamParams, 'betas' | 'fallbacks'> = supportsServerSideFallback(call.model)
    ? { betas: [FALLBACK_BETA], fallbacks: 'default' }
    : {}
  let user = call.user
  // Client-side fallback (Bedrock) pins the retry to the model that accepted.
  const fallbackState = new BetaFallbackState()
  for (let attempt = 1; attempt <= 2; attempt++) {
    const label = attempt === 1 ? call.label : `${call.label} (retry)`
    // Only `{type, schema}` is sent: a format object carrying `parse` would make
    // the SDK parse (and throw) inside finalMessage(), before our checks.
    const stream = client.beta.messages.stream(
      {
        model: call.model,
        max_tokens: call.maxTokens,
        system: call.system,
        messages: [{ role: 'user', content: user }],
        output_config: { effort: call.effort, format: { type: 'json_schema', schema: call.schema } },
        ...fallback,
      },
      { fallbackState },
    )
    let res: BetaMessage
    try {
      res = await stream.finalMessage()
    } catch (e) {
      // Tokens already streamed are billed: record what the stream saw.
      const partial = stream.currentMessage
      if (partial) meter.addTokens(`${label} (failed)`, call.model, partial.usage)
      throw e
    }
    meter.addTokens(label, call.model, res.usage)

    if (res.stop_reason === 'refusal') {
      const details = res.stop_details
      throw new RefusalError(call.label, details?.type === 'refusal' ? details.category : null, fallbackRan(res))
    }
    if (res.stop_reason === 'max_tokens') throw new TruncatedError(call.label, call.maxTokens)
    const schemaFailed = res.stop_reason === 'schema_enforcement_failed'
    if (res.stop_reason !== 'end_turn' && !schemaFailed) {
      throw new Error(`${call.label}: unexpected stop_reason "${res.stop_reason}".`)
    }

    const text = res.content.flatMap((b) => (b.type === 'text' ? [b.text] : [])).join('')
    const parsed: Parsed<T> = schemaFailed
      ? { ok: false, errors: ['The output did not match the response JSON schema (schema_enforcement_failed).'] }
      : call.parse(text)
    if (parsed.ok) return parsed.value
    if (attempt === 2) throw new InvalidOutputError(call.label, parsed.errors)
    user = retryPrompt(call.user, text, parsed.errors)
  }
  throw new Error('unreachable')
}
