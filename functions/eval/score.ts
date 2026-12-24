// Gold eval set for the Evaluator (docs/architecture/gatto-ai-tutor.md,
// "Eval metrikleri"): the gold items, the per-item scoring and the rates.
// Pure code: the runner (run.eval.ts) calls the real Evaluator.

export const GOLD_CATEGORIES = [
  'verb_form',
  'wrong_auxiliary',
  'agreement',
  'article',
  'preposition',
  'word_order',
  'l1_switch',
  'vocabulary',
  'multiple_errors',
  'long_complex',
  'correct',
  'correct_but_different',
  'tone_only',
] as const
export type GoldCategory = (typeof GOLD_CATEGORIES)[number]

export interface GoldError {
  /** The learner's exact words that are wrong (must appear in a user turn). */
  span: string
  type: 'grammar' | 'vocabulary' | 'word_order' | 'l1_switch'
  severity: 'low' | 'medium' | 'high'
  /** Acceptable corrected forms of the span (any one is right). */
  corrections: string[]
}

export interface GoldItem {
  id: string
  category: GoldCategory
  cefr: 'A0' | 'A1' | 'A2' | 'B1'
  userTask?: string
  transcript: { role: 'gatto' | 'user'; text: string }[]
  errors: GoldError[]
  /** Correct (if blunt) learner phrases the Evaluator must not mark as errors. */
  mustNotFlag: string[]
  note?: string
}

/** The Evaluator fields the metrics read (a subset of summarize's result). */
export interface EvaluatorOutput {
  errors: { span: string; type: string }[]
  corrections: { said: string; better: string }[]
  primaryError: { span: string; corrected: string } | null
  scoreReason: string | null
}

export interface ItemScore {
  id: string
  category: GoldCategory
  goldErrors: number
  caught: number
  flagged: number
  flaggedRight: number
  /** null when the item has no gold error. */
  primaryRight: boolean | null
  /** Only for items without gold errors: any error or primary error flagged. */
  unnecessary: boolean
  /** Only meaningful for items with a medium/high gold error. */
  overPraise: boolean
  hasSeriousError: boolean
  hallucinated: number
  forbidden: number
}

export function norm(s: string): string {
  return s
    .toLowerCase()
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/[^a-z0-9' ]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
}

const words = (s: string) => norm(s).split(' ').filter(Boolean)

/** Same stretch of speech: one contains the other, or half the words overlap. */
export function sameSpan(a: string, b: string): boolean {
  const x = norm(a)
  const y = norm(b)
  if (!x || !y) return false
  if (x.includes(y) || y.includes(x)) return true
  const wa = words(a)
  const wb = new Set(words(b))
  const hits = wa.filter((w) => wb.has(w)).length
  return hits / Math.max(wa.length, wb.size) >= 0.5
}

const PRAISE = /\b(perfect|perfectly|flawless|no mistakes|without (any )?mistakes|spot on|native)\b/i

export function scoreItem(item: GoldItem, out: EvaluatorOutput): ItemScore {
  const learner = item.transcript.filter((t) => t.role === 'user').map((t) => t.text).join(' \n ')
  // The primary error usually repeats one of the errors: count each span once.
  const flaggedSpans = [
    ...new Map(
      [...out.errors.map((e) => e.span), ...(out.primaryError ? [out.primaryError.span] : [])].map((s) => [norm(s), s]),
    ).values(),
  ]
  const said = out.corrections.map((c) => c.said)
  const caught = item.errors.filter((g) => [...flaggedSpans, ...said].some((s) => sameSpan(s, g.span))).length
  const flaggedRight = out.errors.filter((e) => item.errors.some((g) => sameSpan(e.span, g.span))).length
  let primaryRight: boolean | null = null
  if (item.errors.length) {
    const p = out.primaryError
    primaryRight =
      !!p && item.errors.some((g) => g.corrections.some((c) => norm(p.corrected).includes(norm(c)) || norm(c).includes(norm(p.corrected))))
  }
  const hasSeriousError = item.errors.some((g) => g.severity !== 'low')
  const forbidden = flaggedSpans.filter((s) => item.mustNotFlag.some((m) => sameSpan(s, m))).length
  return {
    id: item.id,
    category: item.category,
    goldErrors: item.errors.length,
    caught,
    flagged: out.errors.length,
    flaggedRight,
    primaryRight,
    unnecessary: (item.errors.length === 0 && flaggedSpans.length > 0) || forbidden > 0,
    overPraise: hasSeriousError && (caught === 0 || PRAISE.test(out.scoreReason ?? '')),
    hasSeriousError,
    hallucinated: flaggedSpans.filter((s) => !sameSpan(s, learner) && !norm(learner).includes(norm(s))).length,
    forbidden,
  }
}

const rate = (num: number, den: number) => (den === 0 ? 1 : num / den)

export interface EvalReport {
  items: number
  /** Gold errors caught (Speak reference: about 80%). */
  recall: number
  /** Flagged errors that are real (Speak reference: about 85%). */
  precision: number
  primaryAccuracy: number
  /** Correct sentences left uncorrected. */
  noCorrectionRate: number
  overPraiseRate: number
  hallucinationRate: number
}

export function aggregate(scores: ItemScore[]): EvalReport {
  const sum = (f: (s: ItemScore) => number) => scores.reduce((n, s) => n + f(s), 0)
  const withErrors = scores.filter((s) => s.primaryRight !== null)
  const clean = scores.filter((s) => s.goldErrors === 0)
  const serious = scores.filter((s) => s.hasSeriousError)
  return {
    items: scores.length,
    recall: rate(sum((s) => s.caught), sum((s) => s.goldErrors)),
    precision: rate(sum((s) => s.flaggedRight), sum((s) => s.flagged)),
    primaryAccuracy: rate(withErrors.filter((s) => s.primaryRight).length, withErrors.length),
    noCorrectionRate: rate(clean.filter((s) => !s.unnecessary).length, clean.length),
    overPraiseRate: serious.length ? serious.filter((s) => s.overPraise).length / serious.length : 0,
    hallucinationRate: sum((s) => s.flagged) === 0 ? 0 : sum((s) => s.hallucinated) / sum((s) => s.flagged),
  }
}

/** Parses JSON lines (blank lines skipped) and checks every item. */
export function parseGold(text: string): GoldItem[] {
  const items: GoldItem[] = []
  text.split('\n').forEach((line, i) => {
    if (!line.trim()) return
    let o: GoldItem
    try {
      o = JSON.parse(line)
    } catch {
      throw new Error(`line ${i + 1}: not JSON`)
    }
    const where = `line ${i + 1} (${o.id ?? 'no id'})`
    if (typeof o.id !== 'string' || !o.id) throw new Error(`${where}: id missing`)
    if (!GOLD_CATEGORIES.includes(o.category)) throw new Error(`${where}: unknown category ${o.category}`)
    if (!['A0', 'A1', 'A2', 'B1'].includes(o.cefr)) throw new Error(`${where}: bad cefr`)
    if (!Array.isArray(o.transcript) || !o.transcript.some((t) => t.role === 'user' && t.text?.trim())) {
      throw new Error(`${where}: needs a learner turn`)
    }
    const learner = norm(o.transcript.filter((t) => t.role === 'user').map((t) => t.text).join(' \n '))
    for (const e of o.errors ?? []) {
      if (!learner.includes(norm(e.span))) throw new Error(`${where}: error span "${e.span}" is not in the learner's words`)
      if (!['grammar', 'vocabulary', 'word_order', 'l1_switch'].includes(e.type)) throw new Error(`${where}: bad error type`)
      if (!['low', 'medium', 'high'].includes(e.severity)) throw new Error(`${where}: bad severity`)
      if (!Array.isArray(e.corrections) || !e.corrections.length) throw new Error(`${where}: corrections missing`)
    }
    for (const m of o.mustNotFlag ?? []) {
      if (!learner.includes(norm(m))) throw new Error(`${where}: mustNotFlag "${m}" is not in the learner's words`)
    }
    items.push({ ...o, errors: o.errors ?? [], mustNotFlag: o.mustNotFlag ?? [] })
  })
  return items
}
