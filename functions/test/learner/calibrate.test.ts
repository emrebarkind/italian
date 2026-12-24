import { describe, expect, it } from 'vitest'
import { bktLogLikelihood, fitBkt } from '../../src/learner/calibrate.js'

/** Deterministic pseudo-random numbers. */
function rng(seed: number) {
  let s = seed
  return () => ((s = (s * 1103515245 + 12345) % 2 ** 31) / 2 ** 31)
}

function simulate(p: { pInit: number; pLearn: number; pSlip: number; pGuess: number }, learners: number, steps: number) {
  const r = rng(7)
  const seqs: boolean[][] = []
  for (let l = 0; l < learners; l++) {
    let known = r() < p.pInit
    const seq: boolean[] = []
    for (let i = 0; i < steps; i++) {
      seq.push(known ? r() > p.pSlip : r() < p.pGuess)
      if (!known && r() < p.pLearn) known = true
    }
    seqs.push(seq)
  }
  return seqs
}

describe('fitBkt', () => {
  it('recovers the parameters that generated the evidence', () => {
    const truth = { pInit: 0.3, pLearn: 0.2, pSlip: 0.1, pGuess: 0.25 }
    const fit = fitBkt(simulate(truth, 400, 12))
    expect(fit.pInit).toBeCloseTo(truth.pInit, 1)
    expect(fit.pLearn).toBeCloseTo(truth.pLearn, 1)
    expect(fit.pSlip).toBeCloseTo(truth.pSlip, 1)
    expect(fit.pGuess).toBeCloseTo(truth.pGuess, 1)
  })

  it('better parameters have a higher likelihood', () => {
    const truth = { pInit: 0.3, pLearn: 0.2, pSlip: 0.1, pGuess: 0.25 }
    const seqs = simulate(truth, 200, 10)
    expect(bktLogLikelihood(seqs, truth)).toBeGreaterThan(bktLogLikelihood(seqs, { pInit: 0.8, pLearn: 0.6, pSlip: 0.4, pGuess: 0.05 }))
  })

  it('too little evidence keeps the defaults', () => {
    expect(fitBkt([[true]])).toMatchObject({ fitted: false })
  })
})
