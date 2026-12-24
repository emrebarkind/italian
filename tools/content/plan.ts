// Plan file: the editor's per-day brief the generator drafts from.
// Format is documented in README.md; Task 17 writes plans/rome.yaml.
import { readFile } from 'node:fs/promises'
import { parse as parseYaml } from 'yaml'
import * as z from 'zod'

export const CEFR_LEVELS = ['A0', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2'] as const
export type Cefr = (typeof CEFR_LEVELS)[number]

const WORD_ID = /^w_[a-z0-9_]+$/

/** Story categories: everyday life and culture, never travel (spec §0). */
export const CATEGORIES = [
  'Social life', 'Food', 'Art', 'History', 'Traditions', 'Family', 'Daily life', 'Leisure',
] as const

/** Sentences in a short rule: ends of `.`, `!` or `?`. */
function sentenceCount(text: string): number {
  return (text.trim().match(/[.!?]+(\s|$)/g) ?? []).length || 1
}

const Pattern = z.object({
  italian: z.string().trim().min(1),
  english: z.string().trim().min(1),
})

const TargetWord = z.object({
  italian: z.string().trim().min(1),
  english: z.string().trim().min(1),
  /** Optional explicit id; otherwise derived with `wordIdFor`. */
  id: z.string().regex(WORD_ID).optional(),
})

const Day = z
  .object({
    number: z.number().int().min(1),
    theme: z.string().trim().min(1),
    category: z.enum(CATEGORIES),
    /** The day's one grammar point, e.g. "essere" or "c'è / ci sono". */
    grammarFocus: z.string().trim().min(1),
    /** The Notice step: a question about the story, then the rule. */
    notice: z.object({
      question: z.string().trim().min(1),
      rule: z
        .string()
        .trim()
        .min(1)
        .refine((r) => sentenceCount(r) <= 3, { message: 'rule must be at most 3 sentences' }),
    }),
    /** Useful sentences the day teaches (replaces `phrases`). */
    patterns: z.array(Pattern).min(2),
    targetWords: z.array(TargetWord).min(3),
    game: z.enum(['wordMatch', 'painting']),
    /** Word-match only: add the listening round. */
    listenRound: z.boolean().default(false),
    painting: z
      .object({
        title: z.string().trim().min(1),
        artist: z.string().trim().min(1),
        year: z.union([z.string(), z.number()]).transform(String),
        /** Where the public-domain image comes from (e.g. Wikimedia Commons page). */
        imageSource: z.string().trim().min(1),
      })
      .optional(),
    chat: z.object({
      giuliaRole: z.string().trim().min(1),
      userTask: z.string().trim().min(1),
    }),
  })
  .superRefine((d, ctx) => {
    if (d.game === 'painting' && !d.painting) {
      ctx.addIssue({ code: 'custom', path: ['painting'], message: 'a painting game needs painting: {title, artist, year, imageSource}' })
    }
    const seen = new Set<string>()
    for (const w of d.targetWords) {
      const id = w.id ?? wordIdFor(w.italian)
      if (seen.has(id)) ctx.addIssue({ code: 'custom', path: ['targetWords'], message: `duplicate word id ${id}` })
      seen.add(id)
    }
  })

const Plan = z
  .object({
    region: z.string().regex(/^[a-z0-9-]+$/),
    cefr: z.enum(CEFR_LEVELS),
    days: z.array(Day).min(1),
  })
  .superRefine((p, ctx) => {
    const numbers = p.days.map((d) => d.number)
    const dup = numbers.find((n, i) => numbers.indexOf(n) !== i)
    if (dup !== undefined) ctx.addIssue({ code: 'custom', path: ['days'], message: `day ${dup} appears twice` })
  })

export type Plan = z.infer<typeof Plan>
export type PlanDay = z.infer<typeof Day>

const ARTICLE_PREFIX = /^(?:(?:il|lo|la|i|gli|le|un|uno|una)\s+|(?:l|un)['’])/i

/** Stable word id from the Italian form: `il caffè` -> `w_caffe`. */
export function wordIdFor(italian: string): string {
  const bare = italian.trim().replace(ARTICLE_PREFIX, '')
  const slug = bare
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
  return `w_${slug}`
}

/** The Italian of the day's patterns, which the chat scenario must use. */
export function patternPhrases(day: PlanDay): string[] {
  return day.patterns.map((p) => p.italian)
}

export function wordIdsOf(day: PlanDay): string[] {
  return day.targetWords.map((w) => w.id ?? wordIdFor(w.italian))
}

export function parsePlan(yamlText: string): Plan {
  const r = Plan.safeParse(parseYaml(yamlText))
  if (!r.success) {
    const issues = r.error.issues.map((i) => `  - ${i.path.join('.') || '(root)'}: ${i.message}`).join('\n')
    throw new Error(`Invalid plan file:\n${issues}`)
  }
  return r.data
}

export async function loadPlan(path: string): Promise<Plan> {
  return parsePlan(await readFile(path, 'utf8'))
}

export function planDay(plan: Plan, number: number): PlanDay {
  const day = plan.days.find((d) => d.number === number)
  if (!day) throw new Error(`The plan for ${plan.region} has no day ${number}.`)
  return day
}
