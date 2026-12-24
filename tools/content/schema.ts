// The draft model's output: its JSON schema (structured output) and the
// checks run on it before anything is written to Sanity.
import { betaZodOutputFormat } from '@anthropic-ai/sdk/helpers/beta/zod'
import * as z from 'zod'
import { MAX_STORY_WORDS, MIN_STORY_WORDS, STORY_MARKER, validateStoryBody } from '../../cms/schemaTypes/storyBody'
import { patternPhrases, wordIdsOf, type Plan, type PlanDay } from './plan'

/** Articles the cms `word.article` field allows; "" means none. */
export const ARTICLES = ['il', 'lo', 'la', "l'", 'i', 'gli', 'le', 'un', 'uno', 'una', "un'"] as const
export const MAX_CULTURE_NOTES = 3

export interface DraftContext {
  plan: Plan
  day: PlanDay
}

function enumOf(ids: string[]) {
  return z.enum(ids as [string, ...string[]])
}

export function draftSchema(ctx: DraftContext) {
  const wordId = enumOf(wordIdsOf(ctx.day))
  return z.object({
    story: z.object({
      title: z.string().describe('Short magazine-style title.'),
      body: z
        .string()
        .describe(
          `${MIN_STORY_WORDS}-${MAX_STORY_WORDS} words. Mark every Italian day word as [[wordId|surface text]].`,
        ),
      translationEn: z
        .string()
        .describe('Full English translation for A1-A2 stories; empty string for A0 and B1+.'),
    }),
    words: z
      .array(
        z.object({
          wordId,
          italian: z.string().describe('The word or phrase without its article, with correct accents.'),
          article: z.enum([...ARTICLES, '']).describe('Article that goes with the noun, or "" if none.'),
          english: z.string(),
          partOfSpeech: z.string().describe('noun, verb, adjective, adverb, phrase, interjection, number...'),
          ipa: z.string().describe('Standard Italian IPA between slashes, with stress marks.'),
          exampleIt: z.string().describe('Short example sentence, ideally from the story.'),
          exampleEn: z.string(),
        }),
      )
      .describe('Exactly one card per day word.'),
    game: z.object({
      title: z.string(),
      storyAfter: z.string().describe('Painting game: 2-4 sentences about the artwork. Word match: "".'),
      hotspots: z
        .array(
          z.object({
            box: z
              .object({
                x: z.number().min(0).max(1),
                y: z.number().min(0).max(1),
                w: z.number().min(0).max(1),
                h: z.number().min(0).max(1),
              })
              .describe('Fractions of image width/height; top-left origin.'),
            correctWordId: wordId,
            optionWordIds: z.array(wordId).describe('Two wrong choices from the day words.'),
          }),
        )
        .describe('Painting game only; [] for word match.'),
    }),
    chat: z.object({
      giuliaRole: z.string(),
      userTask: z.string().describe("The learner's task, in English, one or two sentences."),
      targetPhrases: z.array(z.string()),
    }),
    cultureNotes: z
      .array(z.object({ title: z.string(), body: z.string().describe('2-4 factual, conservative sentences.') }))
      .describe(`1-${MAX_CULTURE_NOTES} notes.`),
    notice: z
      .object({
        question: z.string().trim().min(1).describe("Points the learner at the grammar focus examples in the story."),
        rule: z.string().trim().min(1).describe('The rule in at most three short sentences.'),
      })
      .describe("The Notice step, built from the plan's notice."),
    patterns: z
      .array(z.object({ italian: z.string().trim().min(1), english: z.string().trim().min(1) }))
      .min(2)
      .describe("The plan's patterns, corrected if needed; at least 2."),
  })
}

export type Draft = z.infer<ReturnType<typeof draftSchema>>

/**
 * JSON schema for `output_config.format` (unsupported constraints moved into
 * descriptions by the SDK). Only the schema is used: validation is local.
 */
export function jsonSchemaOf(schema: z.ZodType): Record<string, unknown> {
  return betaZodOutputFormat(schema).schema as Record<string, unknown>
}

export function draftJsonSchema(ctx: DraftContext): Record<string, unknown> {
  return jsonSchemaOf(draftSchema(ctx))
}

export function storyMarkerIds(body: string): string[] {
  return [...body.matchAll(STORY_MARKER)].map((m) => m[1])
}

/** Checks the schema cannot express. Returns human-readable errors. */
export function checkDraft(d: Draft, ctx: DraftContext): string[] {
  const errors: string[] = []
  const ids = wordIdsOf(ctx.day)
  const known = new Set(ids)

  // Story
  const bodyCheck = validateStoryBody(d.story.body)
  if (bodyCheck !== true) errors.push(`story.body: ${bodyCheck}`)
  const marked = storyMarkerIds(d.story.body)
  for (const id of new Set(marked)) {
    if (!known.has(id)) errors.push(`story.body: marker [[${id}|…]] is not a day word (allowed: ${ids.join(', ')}).`)
  }
  for (const id of ids) {
    if (!marked.includes(id)) errors.push(`story.body: day word ${id} is never marked as [[${id}|…]].`)
  }
  const leftover = d.story.body.replace(STORY_MARKER, '')
  if (/\[\[|\]\]/.test(leftover)) {
    errors.push('story.body: malformed marker; use exactly [[wordId|surface text]].')
  }
  if (['A1', 'A2'].includes(ctx.plan.cefr) && !d.story.translationEn.trim()) {
    errors.push(`story.translationEn: required at ${ctx.plan.cefr}.`)
  }

  // Word cards
  const cardIds = d.words.map((w) => w.wordId)
  for (const id of ids) {
    const n = cardIds.filter((c) => c === id).length
    if (n !== 1) errors.push(`words: expected exactly one card for ${id}, got ${n}.`)
  }
  d.words.forEach((w, i) => {
    for (const k of ['italian', 'english', 'partOfSpeech', 'ipa', 'exampleIt', 'exampleEn'] as const) {
      if (!w[k].trim()) errors.push(`words[${i}].${k}: must not be empty.`)
    }
  })

  // Game
  if (ctx.day.game === 'painting') {
    if (d.game.hotspots.length === 0) errors.push('game.hotspots: a painting game needs at least one hotspot.')
    d.game.hotspots.forEach((h, i) => {
      const { x, y, w, h: hh } = h.box
      if (w <= 0 || hh <= 0 || x + w > 1.0001 || y + hh > 1.0001) {
        errors.push(`game.hotspots[${i}].box: must have positive size and stay inside the image (x+w ≤ 1, y+h ≤ 1).`)
      }
      const opts = new Set(h.optionWordIds)
      if (opts.has(h.correctWordId)) errors.push(`game.hotspots[${i}].optionWordIds: must not include the correct word.`)
      if (opts.size < 2) errors.push(`game.hotspots[${i}].optionWordIds: needs two different wrong choices.`)
    })
    if (!d.game.storyAfter.trim()) errors.push('game.storyAfter: required for a painting game.')
  } else if (d.game.hotspots.length > 0) {
    errors.push('game.hotspots: must be [] for a word-match game.')
  }

  // Chat
  if (!d.chat.giuliaRole.trim()) errors.push('chat.giuliaRole: must not be empty.')
  if (!d.chat.userTask.trim()) errors.push('chat.userTask: must not be empty.')
  const norm = (s: string) => s.trim().toLowerCase()
  const phrases = new Set(d.chat.targetPhrases.map(norm))
  for (const p of patternPhrases(ctx.day)) {
    if (!phrases.has(norm(p))) errors.push(`chat.targetPhrases: must include the plan phrase "${p}".`)
  }

  // Culture notes
  const n = d.cultureNotes.length
  if (n < 1 || n > MAX_CULTURE_NOTES) errors.push(`cultureNotes: expected 1-${MAX_CULTURE_NOTES}, got ${n}.`)
  d.cultureNotes.forEach((c, i) => {
    if (!c.title.trim() || !c.body.trim()) errors.push(`cultureNotes[${i}]: title and body are required.`)
  })

  return errors
}

export type Parsed<T> = { ok: true; value: T } | { ok: false; errors: string[] }

/** JSON parse + schema + content checks. */
export function parseDraft(text: string, ctx: DraftContext): Parsed<Draft> {
  return parseWith(text, draftSchema(ctx), (d) => checkDraft(d, ctx))
}

export function parseWith<T>(text: string, schema: z.ZodType<T>, check: (v: T) => string[] = () => []): Parsed<T> {
  let raw: unknown
  try {
    raw = JSON.parse(text)
  } catch (e) {
    return { ok: false, errors: [`Output is not valid JSON: ${(e as Error).message}`] }
  }
  const r = schema.safeParse(raw)
  if (!r.success) {
    return { ok: false, errors: r.error.issues.map((i) => `${i.path.join('.') || '(root)'}: ${i.message}`) }
  }
  const errors = check(r.data)
  return errors.length ? { ok: false, errors } : { ok: true, value: r.data }
}
