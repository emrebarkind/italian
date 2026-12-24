import { describe, expect, it } from 'vitest'
import { CostMeter } from '../cost'
import { DRAFT_MODEL, ExistingDraftsError, generateDay } from '../generate-day'
import { callStructured, FALLBACK_BETA, InvalidOutputError, RefusalError, TruncatedError } from '../llm'
import { REVIEW_MODEL } from '../review'
import { loadPlan } from '../plan'
import { ApprovedConflictError } from '../sanity'
import { FakeStore, FIXTURE_PLAN, day2Draft, day2Review, fakeAnthropic, message, silent, type Scripted } from './helpers'

const plan = await loadPlan(FIXTURE_PLAN)

function setup(queue: Scripted[], store = new FakeStore()) {
  const { client, calls, headers } = fakeAnthropic(queue)
  const meter = new CostMeter()
  const saved: unknown[] = []
  const warnings: string[] = []
  const out = { log: () => {}, warn: (s: string) => warnings.push(s) }
  const deps = {
    anthropic: client,
    store,
    meter,
    out,
    saveDraft: async (d: unknown) => {
      saved.push(d)
      return `runs/draft-${saved.length}.json`
    },
  }
  const run = (extra: { overwriteDrafts?: boolean; fromDraft?: string; reviseApproved?: boolean } = {}) =>
    generateDay(deps, { plan, region: 'rome', dayNumber: 2, ...extra })
  return { calls, headers, store, meter, saved, warnings, run }
}

const draftMsg = (d: unknown = day2Draft()) => message(JSON.stringify(d))
const reviewMsg = () => message(JSON.stringify(day2Review()), { model: REVIEW_MODEL })
const labels = (m: CostMeter) => m.llm.map((c) => c.label)

describe('generateDay', () => {
  it('drafts (high effort, json schema) and reviews (medium) with the role models; no server-side fallback on Sonnet 4.6', async () => {
    const { calls, headers, store, run } = setup([draftMsg(), reviewMsg()])
    await run()
    expect(calls).toHaveLength(2)
    const [draft, review] = calls
    expect(DRAFT_MODEL).toBe('claude-sonnet-4-6')
    expect(REVIEW_MODEL).toBe('claude-sonnet-4-6')
    expect(draft).toMatchObject({
      model: DRAFT_MODEL,
      stream: true,
      output_config: { effort: 'high', format: { type: 'json_schema' } },
    })
    expect(Object.keys(draft.output_config.format).sort()).toEqual(['schema', 'type'])
    expect(draft.max_tokens).toBeGreaterThanOrEqual(32000)
    expect(draft.system).toContain('Spark')
    expect(draft.system).toMatch(/polite "Vorrei …".*never "Voglio …"/)
    expect(draft.messages[0].content).toContain('w_cornetto')
    expect(review).toMatchObject({
      model: REVIEW_MODEL,
      output_config: { effort: 'medium', format: { type: 'json_schema' } },
    })
    expect(review.messages[0].content).toContain('w_cornetto')
    for (const c of calls) {
      expect(c).not.toHaveProperty('fallbacks')
      expect(c).not.toHaveProperty('thinking')
      expect(c).not.toHaveProperty('temperature')
    }
    for (const h of headers) expect(h['anthropic-beta'] ?? '').not.toContain(FALLBACK_BETA)
    expect(store.commits).toHaveLength(1)
  })

  it('sends the server-side fallback for a Claude 5 model (after the switch to 5.6)', async () => {
    const { client, calls, headers } = fakeAnthropic([message('{"ok":true}', { model: 'claude-opus-5-6' })])
    await callStructured(client, new CostMeter(), {
      label: 'draft',
      model: 'claude-opus-5-6',
      effort: 'xhigh',
      maxTokens: 100,
      system: 's',
      user: 'u',
      schema: { type: 'object' },
      parse: (t) => ({ ok: true, value: JSON.parse(t) }),
    })
    expect(calls[0]).toMatchObject({ model: 'claude-opus-5-6', fallbacks: 'default' })
    expect(headers[0]['anthropic-beta']).toContain(FALLBACK_BETA)
  })

  it('rejects xhigh effort on Sonnet 4.6 before any call', async () => {
    const { client, calls } = fakeAnthropic([])
    await expect(
      callStructured(client, new CostMeter(), {
        label: 'draft',
        model: 'claude-sonnet-4-6',
        effort: 'xhigh',
        maxTokens: 100,
        system: 's',
        user: 'u',
        schema: { type: 'object' },
        parse: (t) => ({ ok: true, value: t }),
      }),
    ).rejects.toThrow(/xhigh.*claude-sonnet-4-6/)
    expect(calls).toHaveLength(0)
  })

  it('retries once with the validation errors when output fails the content checks', async () => {
    const bad = day2Draft()
    bad.story.body += ' [[w_pizza|una pizza]]'
    const { calls, store, meter, run } = setup([draftMsg(bad), draftMsg(), reviewMsg()])
    await run()
    expect(calls).toHaveLength(3)
    const retry = calls[1].messages[0].content as string
    expect(retry).toContain('w_pizza')
    expect(retry).toMatch(/validation/i)
    expect(store.commits).toHaveLength(1)
    expect(labels(meter)).toEqual(['draft', 'draft (retry)', 'review'])
  })

  it('retries once when the JSON does not match the schema (zod), with tokens logged', async () => {
    const bad = day2Draft()
    delete bad.story.title
    const { calls, meter, store, run } = setup([draftMsg(bad), draftMsg(), reviewMsg()])
    await run()
    expect(calls).toHaveLength(3)
    expect(calls[1].messages[0].content).toContain('story.title')
    expect(labels(meter)).toEqual(['draft', 'draft (retry)', 'review'])
    expect(store.commits).toHaveLength(1)
  })

  it('treats schema_enforcement_failed as invalid output and retries once', async () => {
    const { calls, meter, store, run } = setup([
      message('{"story": {', { stop_reason: 'schema_enforcement_failed' as any }),
      draftMsg(),
      reviewMsg(),
    ])
    await run()
    expect(calls).toHaveLength(3)
    expect(calls[1].messages[0].content).toMatch(/schema_enforcement_failed/)
    expect(labels(meter)).toEqual(['draft', 'draft (retry)', 'review'])
    expect(store.commits).toHaveLength(1)
  })

  it('fails after a second invalid output and writes nothing', async () => {
    const { calls, meter, store, run } = setup([message('{"nope": true}'), message('still not it')])
    await expect(run()).rejects.toBeInstanceOf(InvalidOutputError)
    expect(calls).toHaveLength(2)
    expect(labels(meter)).toEqual(['draft', 'draft (retry)'])
    expect(store.commits).toHaveLength(0)
  })

  it('stops on refusal with a clear message and writes nothing', async () => {
    const { calls, meter, store, run } = setup([
      message('', { stop_reason: 'refusal', stop_details: { type: 'refusal', category: 'bio', explanation: null } } as any),
    ])
    const err = await run().catch((e) => e)
    expect(err).toBeInstanceOf(RefusalError)
    expect(err.message).toMatch(/declined.*"bio"/)
    expect(err.message).toMatch(/no fallback model was available/)
    expect(calls).toHaveLength(1)
    expect(labels(meter)).toEqual(['draft'])
    expect(store.commits).toHaveLength(0)
  })

  it('names the fallback only when one ran', () => {
    expect(new RefusalError('draft', 'cyber', true).message).toMatch(/fallback model declined too/)
  })

  it('errors on truncated output (max_tokens) without retrying, tokens logged', async () => {
    const { calls, meter, store, run } = setup([message('{"story": {"title": "A mor', { stop_reason: 'max_tokens' })])
    await expect(run()).rejects.toBeInstanceOf(TruncatedError)
    expect(calls).toHaveLength(1)
    expect(meter.llm).toEqual([expect.objectContaining({ label: 'draft', input_tokens: 1000, output_tokens: 2000 })])
    expect(store.commits).toHaveLength(0)
  })

  it('meters what was streamed when the stream fails midway', async () => {
    const { meter, store, run } = setup([{ streamError: 'Overloaded', partialText: '{"story":', input_tokens: 1234 }])
    await expect(run()).rejects.toThrow(/Overloaded/)
    expect(meter.llm).toEqual([expect.objectContaining({ label: 'draft (failed)', input_tokens: 1234 })])
    expect(store.commits).toHaveLength(0)
  })

  it('refuses before any model call when a published document is approved', async () => {
    const store = new FakeStore()
    store.docs.set('story-rome-2', { _id: 'story-rome-2', _type: 'story', status: 'approved' })
    const { calls, run } = setup([draftMsg(), reviewMsg()], store)
    const err = await run().catch((e) => e)
    expect(err).toBeInstanceOf(ApprovedConflictError)
    expect(err.message).toContain('story-rome-2')
    expect(calls).toHaveLength(0)
    expect(store.commits).toHaveLength(0)
  })

  it('--revise-approved writes drafts beside approved published documents, never touching them', async () => {
    const store = new FakeStore()
    const published = { _id: 'story-rome-2', _type: 'story', status: 'approved' }
    store.docs.set('story-rome-2', published)
    const { warnings, run } = setup([draftMsg(), reviewMsg()], store)
    await run({ reviseApproved: true })
    expect(store.docs.get('story-rome-2')).toEqual(published)
    expect(store.docs.get('drafts.story-rome-2')!.status).toBe('in_review')
    expect(warnings.join('\n')).toContain('story-rome-2')
    for (const d of store.commits[0].docs) expect(d._id.startsWith('drafts.')).toBe(true)
  })

  it('refuses when a day word id already belongs to another document', async () => {
    const store = new FakeStore()
    store.docs.set('word-rome-6-caffe', { _id: 'word-rome-6-caffe', _type: 'word', wordId: 'w_caffe', status: 'approved' })
    const { calls, run } = setup([draftMsg(), reviewMsg()], store)
    await expect(run()).rejects.toThrow(/w_caffe.*word-rome-6-caffe/)
    expect(calls).toHaveLength(0)
  })

  it('fails clearly when the region does not exist in Sanity', async () => {
    const store = new FakeStore()
    store.regions = {}
    const { calls, run } = setup([draftMsg(), reviewMsg()], store)
    await expect(run()).rejects.toThrow(/region "rome"/)
    expect(calls).toHaveLength(0)
  })

  it('the A0 system prompt states the layered-language rule and the notice', async () => {
    const { calls, run } = setup([draftMsg(), reviewMsg()])
    await run()
    const system = JSON.stringify(calls[0])
    expect(system).toContain('simple Italian')
    expect(system).toContain('at least 3 examples')
    expect(system).toContain('Gatto')
    expect(system).not.toContain('Giulia is the learner')
  })

  it('writes the notice and patterns on the day draft', async () => {
    const { store, run } = setup([draftMsg(), reviewMsg()])
    await run()
    const day = store.docs.get('drafts.day-rome-2')!
    expect(day.status).toBe('in_review')
    expect(day.grammarFocus).toBe('vorrei + noun')
    expect(day.noticeQuestion).toBe('What comes right after "vorrei" each time in the story?')
    expect(day.noticeRule).toContain('I would like')
    expect(day.patterns).toEqual([
      { _key: 'p1', _type: 'pattern', italian: 'Vorrei un caffè, per favore.', english: "I'd like a coffee, please." },
      { _key: 'p2', _type: 'pattern', italian: 'Il conto, per favore.', english: 'The bill, please.' },
    ])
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
    expect(meter.llm.map((c) => c.model)).toEqual([DRAFT_MODEL, REVIEW_MODEL])
  })

  it('requires --overwrite-drafts when drafts exist, before any model call', async () => {
    const store = new FakeStore()
    store.docs.set('drafts.story-rome-2', { _id: 'drafts.story-rome-2', _type: 'story', status: 'in_review' })
    const { calls, run } = setup([draftMsg(), reviewMsg()], store)
    const err = await run().catch((e) => e)
    expect(err).toBeInstanceOf(ExistingDraftsError)
    expect(err.message).toContain('drafts.story-rome-2')
    expect(calls).toHaveLength(0)
  })

  it('re-running with --overwrite-drafts replaces the same drafts instead of duplicating', async () => {
    const { store, warnings, run } = setup([draftMsg(), reviewMsg(), draftMsg(), reviewMsg()])
    await run()
    const n = store.docs.size
    await run({ overwriteDrafts: true })
    expect(store.docs.size).toBe(n)
    expect(warnings.join()).toMatch(/Overwriting existing drafts/)
  })

  it('keeps the draft when the review fails, and resumes from it without a new draft call', async () => {
    const first = setup([draftMsg(), message('', { stop_reason: 'refusal', model: REVIEW_MODEL } as any)])
    await expect(first.run()).rejects.toBeInstanceOf(RefusalError)
    expect(first.saved).toHaveLength(1)
    expect(first.warnings.join()).toMatch(/--from-draft runs\/draft-1\.json/)
    expect(first.store.commits).toHaveLength(0)

    const second = setup([reviewMsg()])
    await second.run({ fromDraft: JSON.stringify(first.saved[0]) })
    expect(second.calls.map((c) => c.model)).toEqual([REVIEW_MODEL])
    expect(second.store.commits).toHaveLength(1)
    expect(second.saved).toHaveLength(0)
  })

  it('rejects a saved draft that no longer validates, before any call', async () => {
    const bad = day2Draft()
    bad.words.pop()
    const { calls, run } = setup([reviewMsg()])
    await expect(run({ fromDraft: JSON.stringify(bad) })).rejects.toThrow(/saved draft does not validate/)
    expect(calls).toHaveLength(0)
  })
})
