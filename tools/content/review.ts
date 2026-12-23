// Independent language review of a draft by a second model.
import * as z from 'zod'
import type { CostMeter } from './cost'
import { callStructured, type StreamingClient } from './llm'
import { claudeModel } from './models'
import { wordIdsOf, type Plan, type PlanDay } from './plan'
import { dayBrief, loadPrompt } from './prompts'
import { jsonSchemaOf, parseWith, type Draft } from './schema'

/** Logical model for the review (models.ts; target: Claude Sonnet 5.6). */
export const REVIEW_MODEL = claudeModel('review')
export const REVIEW_EFFORT = 'medium'

export function reviewTargets(day: PlanDay, draft: Draft): string[] {
  return [
    'story',
    'game',
    'chat',
    ...draft.cultureNotes.map((_, i) => `culture:${i + 1}`),
    ...wordIdsOf(day).map((id) => `word:${id}`),
  ]
}

export function reviewSchema(targets: string[]) {
  return z.object({
    summary: z.string(),
    items: z.array(
      z.object({
        target: z.enum(targets as [string, ...string[]]),
        aspect: z.enum(['grammar', 'naturalness', 'level', 'culture']),
        verdict: z.enum(['ok', 'fix']),
        quote: z.string(),
        suggestion: z.string(),
      }),
    ),
  })
}

export type Review = z.infer<ReturnType<typeof reviewSchema>>
export type ReviewItem = Review['items'][number]

export async function reviewDay(
  client: StreamingClient,
  meter: CostMeter,
  input: { plan: Plan; day: PlanDay; draft: Draft },
): Promise<Review> {
  const targets = reviewTargets(input.day, input.draft)
  const schema = reviewSchema(targets)
  return callStructured(client, meter, {
    label: 'review',
    model: REVIEW_MODEL,
    effort: REVIEW_EFFORT,
    maxTokens: 16000,
    system: await loadPrompt('review-day', { cefr: input.plan.cefr }),
    user: `${dayBrief(input.plan, input.day)}\n\n<draft>\n${JSON.stringify(input.draft, null, 2)}\n</draft>`,
    schema: jsonSchemaOf(schema),
    parse: (text) => parseWith(text, schema),
  })
}

function line(i: ReviewItem): string {
  const head = `[${i.verdict === 'fix' ? 'FIX' : 'ok'}] ${i.target} · ${i.aspect}`
  const quote = i.quote.trim() ? `\n    “${i.quote.trim()}”` : ''
  const sugg = i.suggestion.trim() ? `\n    → ${i.suggestion.trim()}` : ''
  return `${head}${quote}${sugg}`
}

/**
 * Plain-text report for a document's `reviewReport` field. `targets`
 * filters the items (all when omitted); fixes come first.
 */
export function formatReport(review: Review, opts: { targets?: (t: string) => boolean; editorNotes?: string[] } = {}): string {
  const items = review.items.filter((i) => (opts.targets ? opts.targets(i.target) : true))
  const sorted = [...items.filter((i) => i.verdict === 'fix'), ...items.filter((i) => i.verdict === 'ok')]
  const fixes = items.filter((i) => i.verdict === 'fix').length
  const parts = [
    `Independent review (${REVIEW_MODEL}): ${fixes} to fix, ${items.length - fixes} ok.`,
    review.summary.trim(),
    ...sorted.map(line),
  ]
  if (opts.editorNotes?.length) parts.push('Editor to-do:', ...opts.editorNotes.map((n) => `- ${n}`))
  return parts.filter(Boolean).join('\n\n')
}
