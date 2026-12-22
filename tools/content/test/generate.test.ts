import { describe, expect, it } from 'vitest'
import { CostMeter } from '../cost'
import { generateDay } from '../generate-day'
import { InvalidOutputError, RefusalError, TruncatedError } from '../llm'
import { loadPlan } from '../plan'
import { ApprovedConflictError } from '../sanity'
import { FakeStore, FIXTURE_PLAN, day2Draft, day2Review, fakeAnthropic, message, silent } from './helpers'

const plan = await loadPlan(FIXTURE_PLAN)

function setup(queue: ReturnType<typeof message>[]) {
  const { client, calls } = fakeAnthropic(queue)
  const store = new FakeStore()
  const meter = new CostMeter()
  const run = () => generateDay({ anthropic: client, store, meter, out: silent }, { plan, region: 'rome', dayNumber: 2 })
  return { calls, store, meter, run }
}

const draftMsg = (d: unknown = day2Draft()) => message(JSON.stringify(d))
const reviewMsg = () => message(JSON.stringify(day2Review()), { model: 'claude-sonnet-5-5' })

describe('generateDay', () => {
  it('drafts with Opus (high effort, json schema, fallback) and reviews with Sonnet (medium)', async () => {
    const { calls, store, run } = setup([draftMsg(), reviewMsg()])
    await run()
    expect(calls).toHaveLength(2)
    const [draft, review] = calls
    expect(draft).toMatchObject({
      model: 'claude-opus-5-5',
      output_config: { effort: 'high', format: { type: 'json_schema' } },
      betas: ['server-side-fallback-2026-07-01'],
      fallbacks: 'default',
    })
    expect(draft.max_tokens).toBeGreaterThanOrEqual(32000)
    expect(draft.system).toContain('Spark')
    expect(draft.messages[0].content).toContain('w_cornetto')
    expect(review).toMatchObject({
      model: 'claude-sonnet-5-5',
      output_config: { effort: 'medium', format: { type: 'json_schema' } },
      betas: ['server-side-fallback-2026-07-01'],
      fallbacks: 'default',
    })
    expect(review.messages[0].content).toContain('w_cornetto')
    expect(store.commits).toHaveLength(1)
  })

  it('retries once with the validation errors when output fails the schema', async () => {
    const bad = day2Draft()
    bad.story.body += ' [[w_pizza|una pizza]]'
    const { calls, store, meter, run } = setup([draftMsg(bad), draftMsg(), reviewMsg()])
    await run()
    expect(calls).toHaveLength(3)
    const retry = calls[1].messages[0].content as string
    expect(retry).toContain('w_pizza')
    expect(retry).toMatch(/validation/i)
    expect(store.commits).toHaveLength(1)
    expect(meter.llm.filter((c) => c.label.startsWith('draft'))).toHaveLength(2)
  })

  it('treats schema_enforcement_failed as invalid output and retries once', async () => {
    const { calls, store, run } = setup([message('', { stop_reason: 'schema_enforcement_failed' as any }), draftMsg(), reviewMsg()])
    await run()
    expect(calls).toHaveLength(3)
    expect(calls[1].messages[0].content).toMatch(/schema_enforcement_failed/)
    expect(store.commits).toHaveLength(1)
  })

  it('fails after a second invalid output and writes nothing', async () => {
    const { calls, store, run } = setup([message('{"nope": true}'), message('still not it')])
    await expect(run()).rejects.toBeInstanceOf(InvalidOutputError)
    expect(calls).toHaveLength(2)
    expect(store.commits).toHaveLength(0)
  })

  it('stops on refusal with a clear message and writes nothing', async () => {
    const { calls, store, run } = setup([
      message('', { stop_reason: 'refusal', stop_details: { type: 'refusal', category: 'bio', explanation: null } } as any),
    ])
    await expect(run()).rejects.toThrow(RefusalError)
    await expect(Promise.reject(new RefusalError('draft', 'bio'))).rejects.toThrow(/declined/)
    expect(calls).toHaveLength(1)
    expect(store.commits).toHaveLength(0)
  })

  it('errors on max_tokens without retrying', async () => {
    const { calls, store, run } = setup([message('{"story":', { stop_reason: 'max_tokens' })])
    await expect(run()).rejects.toBeInstanceOf(TruncatedError)
    expect(calls).toHaveLength(1)
    expect(store.commits).toHaveLength(0)
  })

  it('refuses before any model call when a published document is approved', async () => {
    const { calls, store, run } = setup([draftMsg(), reviewMsg()])
    store.docs.set('story-rome-2', { _id: 'story-rome-2', _type: 'story', status: 'approved' })
    const err = await run().catch((e) => e)
    expect(err).toBeInstanceOf(ApprovedConflictError)
    expect(err.message).toContain('story-rome-2')
    expect(calls).toHaveLength(0)
    expect(store.commits).toHaveLength(0)
  })

  it('refuses when a day word id already belongs to another document', async () => {
    const { calls, store, run } = setup([draftMsg(), reviewMsg()])
    store.docs.set('word-rome-6-caffe', { _id: 'word-rome-6-caffe', _type: 'word', wordId: 'w_caffe', status: 'approved' })
    await expect(run()).rejects.toThrow(/w_caffe.*word-rome-6-caffe/)
    expect(calls).toHaveLength(0)
  })

  it('fails clearly when the region does not exist in Sanity', async () => {
    const { calls, store, run } = setup([draftMsg(), reviewMsg()])
    store.regions = {}
    await expect(run()).rejects.toThrow(/region "rome"/)
    expect(calls).toHaveLength(0)
  })

  it('writes in_review drafts with deterministic ids and the review report', async () => {
    const { store, meter, run } = setup([draftMsg(), reviewMsg()])
    await run()
    const ids = store.commits[0].docs.map((d) => d._id).sort()
    expect(ids).toEqual(
      [
        'drafts.chat-rome-2',
        'drafts.culture-rome-2-1',
        'drafts.day-rome-2',
        'drafts.game-rome-2',
        'drafts.story-rome-2',
        'drafts.word-rome-2-acqua',
        'drafts.word-rome-2-caffe',
        'drafts.word-rome-2-conto',
        'drafts.word-rome-2-cornetto',
        'drafts.word-rome-2-vorrei',
      ].sort(),
    )
    for (const d of store.commits[0].docs) expect(d.status).toBe('in_review')
    const day = store.docs.get('drafts.day-rome-2')!
    expect(day.reviewReport).toContain('Use caffè with the accent.')
    expect(store.docs.get('drafts.word-rome-2-caffe')!.reviewReport).toContain('Use caffè with the accent.')
    expect(meter.llm.map((c) => c.model)).toEqual(['claude-opus-5-5', 'claude-sonnet-5-5'])
  })

  it('re-running replaces the same drafts instead of duplicating', async () => {
    const { store, run } = setup([draftMsg(), reviewMsg(), draftMsg(), reviewMsg()])
    await run()
    const n = store.docs.size
    await run()
    expect(store.docs.size).toBe(n)
  })
})
