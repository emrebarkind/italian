// Director (docs/architecture/gatto-ai-tutor.md, D2): deterministic choices
// at lesson start from the student model. The LLM tutor follows them; it
// does not decide them.
import type { SessionConcept } from '../chat/prompt.js'
import type { Mastery } from './mastery.js'

export type CorrectionStyle = 'soft' | 'balanced' | 'strict'

export interface ReviewConcept {
  id: string
  name: string
  recentErrorTags: string[]
}

export interface LessonPlan {
  correctionStyle: CorrectionStyle
  /** Earlier concepts with errors to bring back, weakest first. */
  reviewConcepts: ReviewConcept[]
  winCondition: string
}

const MAX_REVIEW = 2
const SOFT_BELOW = 0.4
const STRICT_FROM = 0.75

export function directLesson(input: {
  cefr: string
  dayConcepts: SessionConcept[]
  mastery: (Mastery & { name?: string })[]
  userTask?: string
  now: Date
}): LessonPlan {
  const byId = new Map(input.mastery.map((m) => [m.conceptId, m]))
  const today = new Set(input.dayConcepts.map((c) => c.id))

  let correctionStyle: CorrectionStyle = 'balanced'
  if (input.dayConcepts.length) {
    const known =
      input.dayConcepts.reduce((sum, c) => sum + (byId.get(c.id)?.pKnown ?? 0.2), 0) / input.dayConcepts.length
    correctionStyle = known < SOFT_BELOW ? 'soft' : known >= STRICT_FROM ? 'strict' : 'balanced'
  }
  if (input.cefr === 'A0' && correctionStyle === 'strict') correctionStyle = 'balanced'

  const reviewConcepts = input.mastery
    .filter((m) => !today.has(m.conceptId) && m.errors > 0 && m.due.getTime() <= input.now.getTime())
    .sort((a, b) => a.pKnown - b.pKnown)
    .slice(0, MAX_REVIEW)
    .map((m) => ({ id: m.conceptId, name: m.name ?? m.conceptId, recentErrorTags: m.recentErrorTags }))

  const task = input.userTask?.trim() || 'Keep the conversation going.'
  const focus = input.dayConcepts[0]
  const winCondition = focus ? `${task} Use ${focus.name} at least twice.` : task
  return { correctionStyle, reviewConcepts, winCondition }
}

/** The tutor instruction for each correction style. */
export function correctionStyleText(style: CorrectionStyle): string {
  switch (style) {
    case 'soft':
      return 'Soft: only recast errors that break the meaning or that are about today\'s grammar, by saying the right version naturally in your reply. Let small slips go.'
    case 'balanced':
      return 'Balanced: recast clear grammar errors and errors on today\'s words and grammar, once each, naturally inside your reply. Let tiny slips go.'
    case 'strict':
      return 'Strict: the learner knows today\'s grammar, so recast every real error briefly, and ask them to say the corrected sentence once when it is about today\'s grammar.'
  }
}
