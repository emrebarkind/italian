// Cost rates and pure cost math. Claude rates are Anthropic list prices per
// logical model id. With LLM_PROVIDER=bedrock (the default) the calls are
// billed by AWS (to the AWS credits first) at Bedrock's own Claude price,
// which may differ from the Anthropic list price; the ledger stays an
// estimate at these rates.
import { logicalModel } from '../llm/models.js'

export const PAID_CHAT_MINUTES_PER_DAY = 30
export const FREE_CALL_SECONDS = 180
export const DAILY_CALL_SECONDS = 300
export const ENTITLED_CALL_SECONDS = 600

/** USD per million tokens. Add a row before switching a role to a new model. */
export const CLAUDE_USD_PER_MTOK: Record<string, { input: number; output: number }> = {
  // Current model for every role.
  'claude-sonnet-4-6': { input: 3, output: 15 },
  // Turn evaluator (via OpenRouter).
  'claude-haiku-4-5': { input: 1, output: 5 },
  // Targets once the Claude 5.6 quota opens (llm/models.ts TARGET_MODELS).
  'claude-sonnet-5-6': { input: 2, output: 10 },
  'claude-opus-5-6': { input: 4, output: 20 },
}

/** Default ElevenLabs Agents price per call minute (param VOICE_USD_PER_MIN). */
export const DEFAULT_VOICE_USD_PER_MIN = 0.08

/** Default free-chat minutes per day (Remote Config free_chat_minutes_per_day). */
export const DEFAULT_FREE_CHAT_MINUTES_PER_DAY = 5

export interface TokenUsage {
  input_tokens: number
  output_tokens: number
}

/**
 * Estimated USD for one Claude response on [model] (logical or provider id).
 * An unpriced model is logged as an error and estimated at the highest known
 * rate, so the ledger over- rather than under-states (never $0).
 */
export function anthropicUsd(u: TokenUsage, model: string): number {
  let r = CLAUDE_USD_PER_MTOK[logicalModel(model)]
  if (!r) {
    console.error(`No token price for ${model}; add it to CLAUDE_USD_PER_MTOK in cost/constants.ts.`)
    const all = Object.values(CLAUDE_USD_PER_MTOK)
    r = { input: Math.max(...all.map((x) => x.input)), output: Math.max(...all.map((x) => x.output)) }
  }
  return (u.input_tokens * r.input + u.output_tokens * r.output) / 1e6
}

/** Call minutes at [usdPerMin], plus the LLM price ElevenLabs reports. */
export function voiceUsd(o: { durationSecs: number; usdPerMin: number; llmPriceUsd?: number }): number {
  return (o.durationSecs / 60) * o.usdPerMin + (o.llmPriceUsd ?? 0)
}

/**
 * The cost-ledger day (`yyyy-mm-dd`) in the user's IANA timezone (stored on
 * the profile at onboarding); UTC when missing or invalid.
 */
export function costDate(timezone: string | undefined, at: Date): string {
  const fmt = (tz: string) =>
    new Intl.DateTimeFormat('en-CA', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit' }).format(at)
  if (timezone) {
    try {
      return fmt(timezone)
    } catch {
      // invalid zone: fall back to UTC
    }
  }
  return fmt('UTC')
}
