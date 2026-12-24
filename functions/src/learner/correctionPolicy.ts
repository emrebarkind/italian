// Live correction policy: the decision matrix in
// docs/architecture/gatto-ai-tutor.md ("Düzeltme karar matrisi"). The turn
// evaluator proposes errors and severities; this deterministic code decides
// what Gatto does with them. Pronunciation rows wait for the pronunciation
// service; "learner still thinking" is handled by push to talk.
import type { CorrectionStyle } from './director.js'

export interface TurnError {
  span: string
  corrected: string
  severity: 'low' | 'medium' | 'high'
  tag: string
  /** About one of today's concepts. */
  onTodayConcept: boolean
}

export type CorrectionAction =
  /** Summary only. */
  | 'none'
  /** Say the right version naturally in the reply. */
  | 'recast'
  /** Recast plus a short reason. */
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
  /** Live corrections already made in this session. */
  correctionsSoFar: number
}): CorrectionDecision {
  const none: CorrectionDecision = { action: 'none', showRuleCard: false }
  if (!input.errors.length) return none
  const error = [...input.errors].sort((a, b) => RANK[b.severity] - RANK[a.severity] || Number(b.onTodayConcept) - Number(a.onTodayConcept))[0]
  const { style } = input
  const beginner = ['A0', 'A1', 'A2'].includes(input.cefr)
  const repeated = input.earlierTags.includes(error.tag)
  const capped = input.correctionsSoFar >= SESSION_CORRECTION_CAP

  if (capped) {
    if (style === 'soft') return none
    if (style === 'balanced' && error.severity !== 'high') return none
    if (style === 'strict' && error.severity === 'low') return none
  }

  let action: CorrectionAction
  let showRuleCard = false
  if (error.severity === 'high') {
    action = 'confirm'
    showRuleCard = style === 'strict'
  } else if (repeated) {
    action = style === 'strict' ? 'explain' : 'recast'
    showRuleCard = style !== 'soft'
  } else if (error.severity === 'medium' || error.onTodayConcept) {
    action = style === 'soft' ? 'none' : style === 'balanced' ? 'recast' : 'explain'
    showRuleCard = style === 'strict'
  } else {
    action = style === 'strict' ? 'recast' : 'none'
  }
  if (action === 'none') return none
  // Beginners get the rule card more often; B1+ prefers a plain recast.
  if (beginner && (action === 'explain' || repeated || error.onTodayConcept)) showRuleCard = true
  if (!beginner && action === 'recast' && !repeated) showRuleCard = false
  return { action, error, showRuleCard }
}
