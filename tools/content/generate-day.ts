// npm --prefix tools/content run generate -- --region rome --day 2 --plan plans/rome.yaml
//   [--overwrite-drafts] [--from-draft runs/draft-rome-2-<time>.json]
//
// Drafts one day with the draft-role model and has the review-role model
// review it independently (both Claude Sonnet 4.6 today; see models.ts), and writes everything to Sanity as `in_review` drafts.
// Never approves anything and never overwrites approved documents.
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { appendRunLog, CostMeter } from './cost'
import { arg, createAnthropic, createStore, flag, intArg, isMain, optArg, RUNS_DIR, type Out } from './cli'
import { callStructured, type StreamingClient } from './llm'
import { claudeModel } from './models'
import { loadPlan, planDay, wordIdsOf, type Plan } from './plan'
import { dayBrief, loadPrompt } from './prompts'
import { reviewDay } from './review'
import {
  approvedIds,
  assertWritable,
  buildDraftDocuments,
  docIds,
  targetIds,
  writeDrafts,
  type ContentStore,
  type SanityDoc,
} from './sanity'
import { draftJsonSchema, parseDraft, type Draft } from './schema'

/** Logical model for drafting (models.ts; target: Claude Opus 5.6). */
export const DRAFT_MODEL = claudeModel('draft')
export const DRAFT_EFFORT = 'high'
export const DRAFT_MAX_TOKENS = 32000

export interface GenerateDeps {
  anthropic: StreamingClient
  store: ContentStore
  meter: CostMeter
  out: Out
  /** Keeps a paid-for draft so a failed later step can resume; returns the file path. */
  saveDraft: (draft: Draft, region: string, dayNumber: number) => Promise<string>
}

export interface GenerateOpts {
  plan: Plan
  region: string
  dayNumber: number
  /** Replace drafts that already exist for this day (unpublished Studio edits are lost). */
  overwriteDrafts?: boolean
  /** Draft JSON saved by an earlier run: skips the draft call. */
  fromDraft?: string
  /**
   * Write new drafts even where the published version is approved. Only
   * `drafts.*` are written; learners keep seeing the approved version until
   * the editor publishes the new draft.
   */
  reviseApproved?: boolean
}

export class ExistingDraftsError extends Error {
  constructor(readonly ids: string[]) {
    super(
      `Drafts already exist for this day: ${ids.join(', ')}.\n` +
        'Re-running replaces them and loses any unpublished edits made in Studio. ' +
        'Publish or discard what you want to keep, or re-run with --overwrite-drafts.',
    )
    this.name = 'ExistingDraftsError'
  }
}

export async function generateDay(deps: GenerateDeps, opts: GenerateOpts): Promise<{ docs: SanityDoc[] }> {
  const { plan, region, dayNumber } = opts
  if (plan.region !== region) throw new Error(`The plan is for region "${plan.region}", not "${region}".`)
  const day = planDay(plan, dayNumber)
  const ids = docIds(region, dayNumber)
  const wordIds = wordIdsOf(day)
  const ctx = { plan, day }

  // Checks that cost nothing come before any model call.
  let resumed: Draft | undefined
  if (opts.fromDraft !== undefined) {
    const r = parseDraft(opts.fromDraft, ctx)
    if (!r.ok) throw new Error(`The saved draft does not validate for ${region} day ${dayNumber}:\n${r.errors.map((e) => `  - ${e}`).join('\n')}`)
    resumed = r.value
  }
  const regionDoc = await deps.store.findRegion(region)
  if (!regionDoc) throw new Error(`No region "${region}" in Sanity. Create it in Studio (slug "${region}") first.`)
  const conflicts = (await deps.store.findWordsByWordId(wordIds)).filter(
    (w) => w._id.replace(/^drafts\./, '') !== ids.word(w.wordId),
  )
  if (conflicts.length) {
    throw new Error(
      'These word ids already belong to other documents: ' +
        conflicts.map((c) => `${c.wordId} (${c._id})`).join(', ') +
        '. Give the word a different `id` in the plan, or remove it from this day.',
    )
  }
  const targets = targetIds(plan, day)
  const existing = await assertWritable(deps.store, targets, { reviseApproved: opts.reviseApproved })
  const revised = approvedIds(existing)
  if (revised.length) {
    deps.out.warn(
      `Revising approved content: ${revised.join(', ')}. Learners keep the approved version until the editor publishes the new drafts.`,
    )
  }
  const drafts = existing.filter((d) => d._id.startsWith('drafts.')).map((d) => d._id)
  if (drafts.length) {
    if (!opts.overwriteDrafts) throw new ExistingDraftsError(drafts)
    deps.out.warn(`Overwriting existing drafts: ${drafts.join(', ')}`)
  }

  let draft: Draft
  if (resumed) {
    deps.out.log(`Using the saved draft for ${region} day ${dayNumber}; no draft call.`)
    draft = resumed
  } else {
    deps.out.log(`Drafting ${region} day ${dayNumber} (“${day.theme}”) with ${DRAFT_MODEL}…`)
    draft = await callStructured(deps.anthropic, deps.meter, {
      label: 'draft',
      model: DRAFT_MODEL,
      effort: DRAFT_EFFORT,
      maxTokens: DRAFT_MAX_TOKENS,
      system: await loadPrompt('draft-day', { cefr: plan.cefr }),
      user: dayBrief(plan, day),
      schema: draftJsonSchema(ctx),
      parse: (text) => parseDraft(text, ctx),
    })
  }

  try {
    deps.out.log('Reviewing the draft independently…')
    const review = await reviewDay(deps.anthropic, deps.meter, { plan, day, draft })

    // Re-check right before writing: the editor may have approved meanwhile.
    const now = await assertWritable(deps.store, targets, { reviseApproved: opts.reviseApproved })
    const published = new Set(now.filter((d) => !d._id.startsWith('drafts.')).map((d) => d._id))
    const { docs, deleteIds } = buildDraftDocuments({ plan, day, draft, review, region: regionDoc, published })
    await writeDrafts(deps.store, docs, deleteIds)

    const fixes = review.items.filter((i) => i.verdict === 'fix').length
    deps.out.log(`Wrote ${docs.length} drafts (status in_review). Review: ${fixes} item(s) to fix.`)
    deps.out.log(review.summary)
    return { docs }
  } catch (e) {
    if (!resumed) {
      const file = await deps.saveDraft(draft, region, dayNumber)
      deps.out.warn(`The draft was kept in ${file}. Resume without paying for it again with --from-draft ${file}`)
    }
    throw e
  }
}

/** Default `saveDraft`: runs/draft-<region>-<day>-<time>.json. */
export function draftSaver(dir: string) {
  return async (draft: Draft, region: string, dayNumber: number) => {
    await mkdir(dir, { recursive: true })
    const file = join(dir, `draft-${region}-${dayNumber}-${new Date().toISOString().replace(/[:.]/g, '-')}.json`)
    await writeFile(file, JSON.stringify(draft, null, 2) + '\n')
    return file
  }
}

async function main() {
  const region = arg('region')
  const dayNumber = intArg('day')
  const planPath = resolve(process.cwd(), arg('plan'))
  const fromDraftPath = optArg('from-draft')
  const overwriteDrafts = flag('overwrite-drafts')
  const reviseApproved = flag('revise-approved')
  const meter = new CostMeter()
  const out: Out = { log: (s) => console.log(s), warn: (s) => console.warn(s) }
  let error: string | undefined
  try {
    const plan = await loadPlan(planPath)
    const fromDraft = fromDraftPath ? await readFile(resolve(process.cwd(), fromDraftPath), 'utf8') : undefined
    await generateDay(
      { anthropic: createAnthropic(), store: createStore(), meter, out, saveDraft: draftSaver(RUNS_DIR) },
      { plan, region, dayNumber, overwriteDrafts, fromDraft, reviseApproved },
    )
  } catch (e) {
    error = (e as Error).message
    console.error(`\n${error}`)
    process.exitCode = 1
  } finally {
    const args = { region, day: dayNumber, plan: planPath, fromDraft: fromDraftPath, overwriteDrafts, reviseApproved }
    const file = await appendRunLog(RUNS_DIR, { command: 'generate', args, error }, meter)
    console.log(`${meter.summary()} (logged to ${file})`)
  }
}

if (isMain(fileURLToPath(import.meta.url))) await main()
