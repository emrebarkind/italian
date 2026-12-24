// Live correction policy: the decision matrix in
// docs/architecture/gatto-ai-tutor.md ("Düzeltme karar matrisi") with the
// owner's pedagogy rule (2026-12-24): errors outside today's target get a
// natural recast inside the flow; errors on today's target concept get a
// short elicitation so the learner corrects themselves. The turn evaluator
// proposes errors; this deterministic code decides, and Gatto only phrases
// the decision. Pronunciation rows wait for a validated pronunciation service.
import type { CorrectionStyle } from './director.js'

export interface TurnError {
  span: string
  corrected: string
  severity: 'low' | 'medium' | 'high'
  tag: string
  /** About one of today's concepts. */
  onTodayConcept: boolean
  conceptId?: string
}

export type CorrectionAction =
  /** Summary only. */
  | 'none'
  /** Gatto uses the right form naturally in its reply, without pointing at the mistake. */
  | 'recast'
  /** A short prompt so the learner fixes today's target themselves. */
  | 'elicit'
  /** The right form with a very short reason (after an elicitation did not work). */
  | 'explain'
  /** Meaning unclear: "Did you mean …?". */
  | 'confirm'

export interface CorrectionDecision {
  action: CorrectionAction
  error?: TurnError
  showRuleCard: boolean
}

/** Live corrections per session before the cap row applies (tuned by evals). */
export const SESSION_CORRECTION_CAP = 4

const RANK = { low: 0, medium: 1, high: 2 } as const

export function decideCorrection(input: {
  style: CorrectionStyle
  cefr: string
  errors: TurnError[]
  /** Error tags already seen earlier in this session. */
  earlierTags: string[]
  /** Tags Gatto already elicited this session. */
  elicitedTags?: string[]
  /** Live corrections already made in this session. */
  correctionsSoFar: number
}): CorrectionDecision {
  const none: CorrectionDecision = { action: 'none', showRuleCard: false }
  if (!input.errors.length) return none
  const error = [...input.errors].sort(
    (a, b) =>
      Number(b.severity === 'high') - Number(a.severity === 'high') ||
      Number(b.onTodayConcept) - Number(a.onTodayConcept) ||
      RANK[b.severity] - RANK[a.severity],
  )[0]
  const { style } = input
  const beginner = ['A0', 'A1', 'A2'].includes(input.cefr)
  const repeated = input.earlierTags.includes(error.tag)
  const capped = input.correctionsSoFar >= SESSION_CORRECTION_CAP
  const meaningful = error.severity === 'high' || error.onTodayConcept || error.severity === 'medium'

  if (capped) {
    if (style === 'soft') return none
    if (style === 'balanced' && error.severity !== 'high') return none
    if (style === 'strict' && !meaningful) return none
  }

  if (error.severity === 'high') return { action: 'confirm', error, showRuleCard: style === 'strict' }
  if (error.onTodayConcept) {
    const alreadyElicited = (input.elicitedTags ?? []).includes(error.tag)
    return { action: alreadyElicited ? 'explain' : 'elicit', error, showRuleCard: beginner || alreadyElicited }
  }
  return { action: 'recast', error, showRuleCard: repeated && style !== 'soft' }
}
