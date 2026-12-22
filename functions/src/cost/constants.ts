// Cost rates and pure cost math. Anthropic rates: Claude Opus 5.5 list price.
// With LLM_PROVIDER=bedrock (the default) the calls are billed by AWS (to the
// AWS credits first) at Bedrock's own Claude price, which may differ from the
// Anthropic list price; the ledger stays an estimate at these rates.

export const OPUS_INPUT_USD_PER_MTOK = 4
export const OPUS_OUTPUT_USD_PER_MTOK = 20

/** Default ElevenLabs Agents price per call minute (param VOICE_USD_PER_MIN). */
export const DEFAULT_VOICE_USD_PER_MIN = 0.08

/** Default free-chat minutes per day (Remote Config free_chat_minutes_per_day). */
export const DEFAULT_FREE_CHAT_MINUTES_PER_DAY = 5

export interface TokenUsage {
  input_tokens: number
  output_tokens: number
}

export function anthropicUsd(u: TokenUsage): number {
  return (u.input_tokens * OPUS_INPUT_USD_PER_MTOK + u.output_tokens * OPUS_OUTPUT_USD_PER_MTOK) / 1e6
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
