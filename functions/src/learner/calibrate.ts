// Phase 4 calibration: fit the BKT parameters to our own evidence logs
// (users/{uid}/concept_evidence, one ordered sequence per learner and
// concept) by maximum likelihood over a grid. Run offline
// (eval/calibrate.eval.ts) once enough learners have practised; then set
// the result in mastery.ts BKT.
import { BKT } from './mastery.js'

export interface BktParams {
  pInit: number
  pLearn: number
  pSlip: number
  pGuess: number
}

/** Below this many observations the defaults stay. */
export const MIN_OBSERVATIONS = 200

export function bktLogLikelihood(sequences: boolean[][], p: BktParams): number {
  let ll = 0
  for (const seq of sequences) {
    let known = p.pInit
    for (const ok of seq) {
      const pOk = known * (1 - p.pSlip) + (1 - known) * p.pGuess
      ll += Math.log(ok ? pOk : 1 - pOk)
      const post = ok ? (known * (1 - p.pSlip)) / pOk : (known * p.pSlip) / (1 - pOk)
      known = post + (1 - post) * p.pLearn
    }
  }
  return ll
}

const grid = (from: number, to: number, step: number) => {
  const out: number[] = []
  for (let x = from; x <= to + 1e-9; x += step) out.push(Math.round(x * 100) / 100)
  return out
}

export function fitBkt(sequences: boolean[][]): BktParams & { fitted: boolean; observations: number } {
  const observations = sequences.reduce((n, s) => n + s.length, 0)
  if (observations < MIN_OBSERVATIONS) return { ...BKT, fitted: false, observations }
  let best: BktParams = { ...BKT }
  let bestLl = -Infinity
  // pSlip and pGuess stay below 0.5 so "knows it" means "mostly right".
  for (const pInit of grid(0.05, 0.9, 0.05))
    for (const pLearn of grid(0.05, 0.6, 0.05))
      for (const pSlip of grid(0.02, 0.3, 0.02))
        for (const pGuess of grid(0.05, 0.45, 0.05)) {
          const ll = bktLogLikelihood(sequences, { pInit, pLearn, pSlip, pGuess })
          if (ll > bestLl) {
            bestLl = ll
            best = { pInit, pLearn, pSlip, pGuess }
          }
        }
  return { ...best, fitted: true, observations }
}
