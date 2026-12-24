// Student model, one record per concept (docs/architecture/gatto-ai-tutor.md,
// D1): Bayesian Knowledge Tracing for "does the learner know it" and a
// simple FSRS-style stability for "when to practise it again". Parameters
// are starting values; Phase 4 fits them to our own logs.

export const BKT = { pInit: 0.2, pLearn: 0.15, pSlip: 0.1, pGuess: 0.2 } as const
export const INITIAL_STABILITY_DAYS = 1
/** Stability growth per correct use, damped as mastery rises. */
const GROWTH = 2.5
const MAX_STABILITY_DAYS = 180
const MAX_TAGS = 5

export interface Mastery {
  conceptId: string
  /** P(learner knows the concept), BKT. */
  pKnown: number
  attempts: number
  correct: number
  errors: number
  stabilityDays: number
  due: Date
  /** Newest first, distinct. */
  recentErrorTags: string[]
  updatedAt: Date
}

export interface Evidence {
  outcome: 'correct_use' | 'error'
  errorTag?: string
}

export function newMastery(conceptId: string, now: Date): Mastery {
  return {
    conceptId,
    pKnown: BKT.pInit,
    attempts: 0,
    correct: 0,
    errors: 0,
    stabilityDays: INITIAL_STABILITY_DAYS,
    due: now,
    recentErrorTags: [],
    updatedAt: now,
  }
}

const addDays = (d: Date, n: number) => new Date(d.getTime() + n * 86_400_000)
const clamp01 = (x: number) => Math.min(1, Math.max(0, x))

export function updateMastery(m: Mastery, e: Evidence, now: Date): Mastery {
  const ok = e.outcome === 'correct_use'
  const { pSlip, pGuess, pLearn } = BKT
  const p = m.pKnown
  const posterior = ok
    ? (p * (1 - pSlip)) / (p * (1 - pSlip) + (1 - p) * pGuess)
    : (p * pSlip) / (p * pSlip + (1 - p) * (1 - pGuess))
  const pKnown = clamp01(posterior + (1 - posterior) * pLearn)
  const stabilityDays = ok
    ? Math.min(MAX_STABILITY_DAYS, m.stabilityDays * (1 + GROWTH * (1 - p * 0.5)))
    : INITIAL_STABILITY_DAYS
  const recentErrorTags =
    !ok && e.errorTag ? [e.errorTag, ...m.recentErrorTags.filter((t) => t !== e.errorTag)].slice(0, MAX_TAGS) : m.recentErrorTags
  return {
    ...m,
    pKnown,
    attempts: m.attempts + 1,
    correct: m.correct + (ok ? 1 : 0),
    errors: m.errors + (ok ? 0 : 1),
    stabilityDays,
    due: addDays(now, stabilityDays),
    recentErrorTags,
    updatedAt: now,
  }
}
