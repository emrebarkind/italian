// npm --prefix tools/content run generate -- --region rome --day 2 --plan plans/rome.yaml
//
// Drafts one day with Claude Opus 5.5, has Claude Sonnet 5.5 review it
// independently, and writes everything to Sanity as `in_review` drafts.
// Never approves anything and never overwrites approved documents.
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { appendRunLog, CostMeter } from './cost'
import { arg, createAnthropic, createStore, intArg, isMain, RUNS_DIR, type Out } from './cli'
import { callStructured, type StreamingClient } from './llm'
import { loadPlan, planDay, wordIdsOf, type Plan } from './plan'
import { dayBrief, loadPrompt } from './prompts'
import { reviewDay } from './review'
import {
  assertWritable,
  buildDraftDocuments,
  docIds,
  targetIds,
  writeDrafts,
  type ContentStore,
  type SanityDoc,
} from './sanity'
import { draftFormat, parseDraft } from './schema'

export const DRAFT_MODEL = 'claude-opus-5-5'
export const DRAFT_EFFORT = 'high'
export const DRAFT_MAX_TOKENS = 32000

export interface GenerateDeps {
  anthropic: StreamingClient
  store: ContentStore
  meter: CostMeter
  out: Out
}

export async function generateDay(
  deps: GenerateDeps,
  opts: { plan: Plan; region: string; dayNumber: number },
): Promise<{ docs: SanityDoc[] }> {
  const { plan, region, dayNumber } = opts
  if (plan.region !== region) throw new Error(`The plan is for region "${plan.region}", not "${region}".`)
  const day = planDay(plan, dayNumber)
  const ids = docIds(region, dayNumber)
  const wordIds = wordIdsOf(day)

  // Checks that cost nothing come before any model call.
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
  await assertWritable(deps.store, targets)

  deps.out.log(`Drafting ${region} day ${dayNumber} (“${day.theme}”) with ${DRAFT_MODEL}…`)
  const ctx = { plan, day }
  const draft = await callStructured(deps.anthropic, deps.meter, {
    label: 'draft',
    model: DRAFT_MODEL,
    effort: DRAFT_EFFORT,
    maxTokens: DRAFT_MAX_TOKENS,
    system: await loadPrompt('draft-day', { cefr: plan.cefr }),
    user: dayBrief(plan, day),
    format: draftFormat(ctx),
    parse: (text) => parseDraft(text, ctx),
  })

  deps.out.log('Reviewing the draft independently…')
  const review = await reviewDay(deps.anthropic, deps.meter, { plan, day, draft })

  // Re-check right before writing: the editor may have approved meanwhile.
  const existing = await assertWritable(deps.store, targets)
  const published = new Set(existing.filter((d) => !d._id.startsWith('drafts.')).map((d) => d._id))
  const { docs, deleteIds } = buildDraftDocuments({ plan, day, draft, review, region: regionDoc, published })
  await writeDrafts(deps.store, docs, deleteIds)

  const fixes = review.items.filter((i) => i.verdict === 'fix').length
  deps.out.log(`Wrote ${docs.length} drafts (status in_review). Review: ${fixes} item(s) to fix.`)
  deps.out.log(review.summary)
  return { docs }
}

async function main() {
  const region = arg('region')
  const dayNumber = intArg('day')
  const planPath = resolve(process.cwd(), arg('plan'))
  const meter = new CostMeter()
  const out: Out = { log: (s) => console.log(s), warn: (s) => console.warn(s) }
  let error: string | undefined
  try {
    const plan = await loadPlan(planPath)
    await generateDay({ anthropic: createAnthropic(), store: createStore(), meter, out }, { plan, region, dayNumber })
  } catch (e) {
    error = (e as Error).message
    console.error(`\n${error}`)
    process.exitCode = 1
  } finally {
    const file = await appendRunLog(RUNS_DIR, { command: 'generate', args: { region, day: dayNumber, plan: planPath }, error }, meter)
    console.log(`${meter.summary()} (logged to ${file})`)
  }
}

if (isMain(fileURLToPath(import.meta.url))) await main()
