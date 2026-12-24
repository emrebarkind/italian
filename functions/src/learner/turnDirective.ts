// What Gatto must do this turn, as one instruction for the Tutor LLM. The
// Director decides (correctionPolicy + shouldWrapUp); the LLM only phrases.
import type { CorrectionDecision } from './correctionPolicy.js'

/** The Director's wrap-up rule: task done (after a real exchange) or limits reached. */
export function shouldWrapUp(i: {
  taskComplete: boolean
  userTurns: number
  elapsedSecs: number
  maxCallSeconds: number
  maxUserTurns: number
}): boolean {
  if (i.taskComplete && i.userTurns >= 3) return true
  if (i.maxCallSeconds > 0 && i.elapsedSecs >= i.maxCallSeconds - 30) return true
  return i.userTurns >= i.maxUserTurns - 1
}

export function turnInstruction(i: {
  decision: CorrectionDecision
  wrapUp: boolean
  conceptName?: string
  didYouMean?: string
}): string {
  const e = i.decision.error
  let correction: string
  switch (i.decision.action) {
    case 'recast':
      correction = `Use the correct form "${e!.corrected}" naturally in your reply, as part of the conversation. Do not point out the mistake and do not explain.`
      break
    case 'elicit':
      correction =
        `The learner said "${e!.span}", which is wrong in today's grammar${i.conceptName ? ` (${i.conceptName})` : ''}. ` +
        'Do not give the answer. In one short, friendly sentence, nudge them to fix it themselves (for example ask them to try that bit again, or give a one-word hint), then stop and wait.'
      break
    case 'explain':
      correction = `Give the correct form "${e!.corrected}" with a reason of at most eight words, then ask them to say the sentence once.`
      break
    case 'confirm':
      correction = `The meaning is unclear. Ask: Did you mean "${i.didYouMean ?? e!.corrected}"? Do not explain the grammar.`
      break
    default:
      correction = 'Do not correct anything this turn; just keep the conversation going.'
  }
  const ending = i.wrapUp
    ? 'Then wrap up warmly in one sentence, say goodbye ("Ciao, a presto!") and write <end/> after your last word.'
    : 'Do not say goodbye or end the chat.'
  // Short replies keep turns fast (owner rule: under 4 s) and leave room for the learner.
  return `${correction} ${ending} Keep your whole reply to at most two short sentences.`
}
