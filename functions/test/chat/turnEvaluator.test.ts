import { describe, expect, it, vi } from 'vitest'
import type { MessagesClient } from '../../src/chat/summarize.js'
import { evaluateTurn, parseTurnErrors, TURN_MODEL } from '../../src/chat/turnEvaluator.js'

const concepts = [{ id: 'it.essere.present', name: 'Essere', ruleEn: 'Sono, sei, è.' }]

describe('parseTurnErrors', () => {
  it('keeps valid errors whose span the learner said, and flags today\'s concepts', () => {
    const errs = parseTurnErrors(
      {
        errors: [
          { span: 'io è', corrected: 'io sono', severity: 'medium', tag: 'essere_person', conceptId: 'it.essere.present', confidence: 0.9 },
          { span: 'not said', corrected: 'x', severity: 'high', tag: 't', conceptId: '', confidence: 0.9 },
          { span: 'stanco', corrected: 'stanca', severity: 'low', tag: 'agreement', conceptId: '', confidence: 0.3 },
          { span: 'stanco', corrected: 'stanchi', severity: 'huge', tag: 'agreement', conceptId: '', confidence: 0.9 },
        ],
      },
      'Io è stanco',
      ['it.essere.present'],
    )
    expect(errs).toEqual([
      { span: 'io è', corrected: 'io sono', severity: 'medium', tag: 'essere_person', onTodayConcept: true, conceptId: 'it.essere.present' },
    ])
  })

  it('bad output gives no errors', () => {
    expect(parseTurnErrors(null, 'x', [])).toEqual([])
    expect(parseTurnErrors({ errors: 'no' }, 'x', [])).toEqual([])
  })
})

describe('evaluateTurn', () => {
  it('asks Claude with a JSON schema about the learner line only, and reports usage', async () => {
    const create = vi.fn(async () => ({
      content: [{ type: 'text', text: JSON.stringify({ errors: [], taskComplete: true, intendedMeaningEn: 'I am Emre.', didYouMean: '' }) }],
      stop_reason: 'end_turn',
      usage: { input_tokens: 300, output_tokens: 20 },
    }))
    const r = await evaluateTurn({ messages: { create } } as unknown as MessagesClient, {
      learnerText: 'Sono Emre.',
      gattoBefore: 'Come ti chiami?',
      concepts,
    })
    expect(r).toEqual({
      errors: [],
      taskComplete: true,
      intendedMeaningEn: 'I am Emre.',
      didYouMean: '',
      usage: { input_tokens: 300, output_tokens: 20 },
    })
    const p = (create.mock.calls as unknown as any[][])[0][0]
    expect(p.model).toBe(TURN_MODEL)
    expect(TURN_MODEL).toBe('claude-haiku-4-5')
    expect(p.output_config.format.type).toBe('json_schema')
    expect(p.messages[0].content).toContain('<learner>Sono Emre.</learner>')
    expect(p.messages[0].content).toContain('it.essere.present: Essere')
  })

  it('a failed call gives no errors instead of throwing', async () => {
    const create = vi.fn(async () => {
      throw new Error('down')
    })
    const r = await evaluateTurn({ messages: { create } } as unknown as MessagesClient, { learnerText: 'x', concepts: [] })
    expect(r).toEqual({ errors: [], taskComplete: false, intendedMeaningEn: '', didYouMean: '', usage: null })
  })
})
