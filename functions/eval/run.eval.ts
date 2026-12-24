// Runs the real Evaluator (summarize) on the gold set and reports the
// metrics. Spends LLM credits (about $1-2 for 250 items on Sonnet 4.6):
//   cd functions && node --env-file=../tools/content/.env node_modules/vitest/vitest.mjs run -c vitest.eval.config.ts
// Writes eval/reports/<timestamp>.json.
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { it } from 'vitest'
import { summarize } from '../src/chat/summarize.js'
import { createLlmClient, DEFAULT_AWS_REGION, llmProviderFromEnv } from '../src/llm/client.js'
import { aggregate, GOLD_CATEGORIES, parseGold, scoreItem, type ItemScore } from './score.js'

const dir = join(import.meta.dirname, 'gold')
const only = process.env.EVAL_ONLY?.split(',').map((s) => s.trim())
const items = readdirSync(dir)
  .filter((f) => f.endsWith('.jsonl'))
  .flatMap((f) => parseGold(readFileSync(join(dir, f), 'utf8')))
  .filter((i) => !only || only.includes(i.category))

/** Bedrock quotas are small: retry 429s with exponential backoff. */
async function withBackoff<T>(f: () => Promise<T>, tries = 7): Promise<T> {
  for (let i = 0; ; i++) {
    try {
      return await f()
    } catch (e) {
      if (i >= tries - 1 || !/429|Too many requests|throttl/i.test(String(e))) throw e
      await new Promise((r) => setTimeout(r, 2000 * 2 ** i))
    }
  }
}

it(`Evaluator on ${items.length} gold items`, async () => {
  const client = createLlmClient({
    provider: llmProviderFromEnv(),
    awsRegion: process.env.AWS_REGION ?? DEFAULT_AWS_REGION,
    secret: (n) => process.env[n] ?? '',
  })
  const scores: ItemScore[] = []
  const misses: unknown[] = []
  let next = 0
  const worker = async () => {
    while (next < items.length) {
      const item = items[next++]
      try {
        const r = await withBackoff(() =>
          summarize(client, { transcript: item.transcript, targetWords: [], userTask: item.userTask }),
        )
        const s = r.summary
        const out = s
          ? { errors: s.errors, corrections: s.corrections, primaryError: s.primaryError ?? null, scoreReason: s.scoreReason }
          : { errors: [], corrections: [], primaryError: null, scoreReason: null }
        const sc = scoreItem(item, out)
        scores.push(sc)
        if (sc.caught < sc.goldErrors || sc.unnecessary || sc.hallucinated || sc.primaryRight === false) {
          misses.push({ id: item.id, category: item.category, gold: item.errors, mustNotFlag: item.mustNotFlag, got: out })
        }
      } catch (e) {
        misses.push({ id: item.id, error: String(e) })
      }
    }
  }
  await Promise.all(Array.from({ length: Number(process.env.EVAL_CONCURRENCY ?? 1) }, worker))
  const overall = aggregate(scores)
  const byCategory = Object.fromEntries(
    GOLD_CATEGORIES.map((c) => [c, aggregate(scores.filter((s) => s.category === c))]).filter(([, a]) => (a as { items: number }).items > 0),
  )
  const report = { at: new Date().toISOString(), overall, byCategory, misses }
  mkdirSync(join(import.meta.dirname, 'reports'), { recursive: true })
  const file = join(import.meta.dirname, 'reports', `${report.at.replace(/[:.]/g, '-')}.json`)
  writeFileSync(file, JSON.stringify(report, null, 2))
  console.log(JSON.stringify({ overall, byCategory }, null, 2), `\nreport: ${file}`)
}, 3_600_000)
