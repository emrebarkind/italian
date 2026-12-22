// One structured-output Claude call: streaming, stop_reason handling,
// server-side refusal fallback, and one retry on invalid output.
import type Anthropic from '@anthropic-ai/sdk'
import type { BetaMessage, MessageCreateParamsStreaming } from '@anthropic-ai/sdk/resources/beta/messages/messages'
import type { CostMeter } from './cost'
import type { Parsed } from './schema'

/** Server-side refusal fallback: the API re-runs a declined request on the model Anthropic recommends. */
export const FALLBACK_BETA = 'server-side-fallback-2026-07-01'

type StreamParams = Omit<MessageCreateParamsStreaming, 'stream'>

/** The slice of the Anthropic client we use; tests pass a fake. */
export interface StreamingClient {
  beta: { messages: { stream(params: StreamParams): { finalMessage(): Promise<BetaMessage> } } }
}

// Compile-time check that the real SDK client satisfies the slice.
export const _clientFits = (c: Anthropic): StreamingClient => c

export class RefusalError extends Error {
  constructor(label: string, category: string | null | undefined) {
    super(
      `${label}: the model declined this request (refusal${category ? `, category "${category}"` : ''}), ` +
        'and the fallback model declined too. Nothing was written. Rephrase the plan entry (theme, words, chat task) and run again.',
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
  format: { type: 'json_schema'; schema: Record<string, unknown> }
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

/** Runs the call; on invalid output retries once with the errors appended, then throws. */
export async function callStructured<T>(client: StreamingClient, meter: CostMeter, call: StructuredCall<T>): Promise<T> {
  let user = call.user
  for (let attempt = 1; attempt <= 2; attempt++) {
    const label = attempt === 1 ? call.label : `${call.label} (retry)`
    const res = await client.beta.messages
      .stream({
        model: call.model,
        max_tokens: call.maxTokens,
        system: call.system,
        messages: [{ role: 'user', content: user }],
        output_config: { effort: call.effort, format: call.format },
        betas: [FALLBACK_BETA],
        fallbacks: 'default',
      })
      .finalMessage()
    meter.addTokens(label, call.model, res.usage)

    if (res.stop_reason === 'refusal') {
      const details = res.stop_details
      throw new RefusalError(call.label, details?.type === 'refusal' ? details.category : null)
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
