// Token / character cost of a content run and the runs/<date>.json log.
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { join } from 'node:path'
import { logicalModel } from './models'

/**
 * USD per million tokens (input, output). Anthropic list prices, keyed by
 * logical model id. With LLM_PROVIDER=bedrock (the default) AWS bills the
 * calls (to the AWS credits first) at Bedrock's own Claude price, which may
 * differ; the run log stays an estimate at these rates.
 */
export const TOKEN_RATES: Record<string, { input: number; output: number }> = {
  // Current model for every role.
  'claude-sonnet-4-6': { input: 3, output: 15 },
  // Targets once the Claude 5.6 quota opens (models.ts TARGET_MODELS).
  'claude-opus-5-6': { input: 4, output: 20 },
  'claude-sonnet-5-6': { input: 2, output: 10 },
  // Possible server-side fallback targets (Claude API, 5.x models only).
  'claude-opus-5-5': { input: 4, output: 20 },
  'claude-sonnet-5-5': { input: 2, output: 10 },
  'claude-opus-5': { input: 5, output: 25 },
  'claude-opus-4-8': { input: 5, output: 25 },
  'claude-sonnet-5': { input: 2, output: 10 },
}

/** ElevenLabs API list price for Multilingual v2, USD per 1,000 characters. */
export const DEFAULT_TTS_USD_PER_1K_CHARS = 0.08

export interface Usage {
  input_tokens: number
  output_tokens: number
  iterations?: { type: string; model?: string | null; input_tokens: number; output_tokens: number }[] | null
}

function rate(model: string) {
  const r = TOKEN_RATES[logicalModel(model)]
  if (!r) throw new Error(`No token price for model ${model}; add it to TOKEN_RATES in cost.ts.`)
  return r
}

const usd = (model: string, input: number, output: number) => {
  const r = rate(model)
  return (input * r.input + output * r.output) / 1e6
}

/**
 * USD for one response. With server-side fallback, `usage.iterations` lists
 * each model that ran; each is priced at its own rate.
 */
export function tokensUsd(model: string, u: Usage): number {
  if (u.iterations && u.iterations.length) {
    // An unpriced fallback model is estimated at the requested model's rate.
    const priced = (m: string | null | undefined) => (m && TOKEN_RATES[logicalModel(m)] ? m : model)
    return u.iterations.reduce((s, it) => s + usd(priced(it.model), it.input_tokens, it.output_tokens), 0)
  }
  return usd(model, u.input_tokens, u.output_tokens)
}

export function ttsUsd(characters: number, usdPer1kChars: number): number {
  return (characters / 1000) * usdPer1kChars
}

export interface LlmCost {
  label: string
  model: string
  input_tokens: number
  output_tokens: number
  usd: number
}

export interface TtsCost {
  label: string
  characters: number
  usd: number
}

export class CostMeter {
  readonly llm: LlmCost[] = []
  readonly tts: TtsCost[] = []

  addTokens(label: string, model: string, u: Usage): void {
    const input = u.iterations?.length ? u.iterations.reduce((s, i) => s + i.input_tokens, 0) : u.input_tokens
    const output = u.iterations?.length ? u.iterations.reduce((s, i) => s + i.output_tokens, 0) : u.output_tokens
    this.llm.push({ label, model, input_tokens: input, output_tokens: output, usd: tokensUsd(model, u) })
  }

  addTts(label: string, characters: number, usdPer1kChars: number): void {
    this.tts.push({ label, characters, usd: ttsUsd(characters, usdPer1kChars) })
  }

  get totalUsd(): number {
    return [...this.llm, ...this.tts].reduce((s, c) => s + c.usd, 0)
  }

  summary(): string {
    const inT = this.llm.reduce((s, c) => s + c.input_tokens, 0)
    const outT = this.llm.reduce((s, c) => s + c.output_tokens, 0)
    const chars = this.tts.reduce((s, c) => s + c.characters, 0)
    return `Tokens in/out: ${inT}/${outT}; TTS characters: ${chars}; total ≈ $${this.totalUsd.toFixed(4)}`
  }
}

/** Appends this run to `<dir>/<yyyy-mm-dd>.json` (UTC date, JSON array). */
export async function appendRunLog(
  dir: string,
  run: { command: string; args: Record<string, unknown>; error?: string },
  meter: CostMeter,
  at: Date = new Date(),
): Promise<string> {
  await mkdir(dir, { recursive: true })
  const file = join(dir, `${at.toISOString().slice(0, 10)}.json`)
  let runs: unknown[] = []
  try {
    runs = JSON.parse(await readFile(file, 'utf8'))
    if (!Array.isArray(runs)) runs = []
  } catch {
    // first run of the day
  }
  runs.push({ at: at.toISOString(), ...run, llm: meter.llm, tts: meter.tts, totalUsd: meter.totalUsd })
  await writeFile(file, JSON.stringify(runs, null, 2) + '\n')
  return file
}
