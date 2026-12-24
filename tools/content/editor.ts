// Editor tools for a day's drafts in Sanity: read them to a JSON file, check
// them against the lesson rules, and write corrected drafts back. Only
// drafts.* documents are read or written; nothing is ever approved here.
//
//   npm --prefix tools/content run editor -- get   --region rome --day 1 --plan plans/rome.yaml
//   npm --prefix tools/content run editor -- check --region rome --day 1 --plan plans/rome.yaml
//   npm --prefix tools/content run editor -- put   --file runs/editor/rome-1.json
import './loadEnv'
import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import {
  MAX_STORY_WORDS,
  MIN_STORY_WORDS,
  STORY_MARKER,
  countStoryWords,
  sentenceKey,
  storySentences,
} from '../../cms/schemaTypes/storyBody'
import { RUNS_DIR, arg, createStore, isMain, optArg } from './cli'
import { loadPlan, patternPhrases, planDay, wordIdsOf, type Plan, type PlanDay } from './plan'
import { docIds, draftId, targetIds, writeDrafts, type ContentStore, type SanityDoc } from './sanity'

/** Sanity system fields that must not be sent back on write. */
const SYSTEM_FIELDS = ['_rev', '_createdAt', '_updatedAt']

/** The day's existing drafts (drafts.* only). */
export async function getDayDrafts(store: ContentStore, plan: Plan, day: PlanDay): Promise<Record<string, any>[]> {
  return store.fetchDocs(targetIds(plan, day).map(draftId))
}

function sentences(text: string): number {
  return (text.trim().match(/[.!?]+(\s|$)/g) ?? []).length || 1
}

const norm = (s: string) => s.trim().toLowerCase().replace(/[.!?…]+$/, '')

/** The longest bridge the Notice step shows (cms day.bridge allows 240). */
export const MAX_BRIDGE_CHARS = 240

const filled = (v: unknown) => typeof v === 'string' && v.trim() !== ''

/** Problems with a story's per-sentence translations against its body. */
function sentenceIssues(id: string, body: string, entries: { italian?: string; english?: string }[]): string[] {
  // A "sentence" with no words (a stray quote, the dots of "...") gets no entry.
  const read = storySentences(body).filter((s) => sentenceKey(s) !== '')
  if (entries.length === 0) return [`${id}: sentences is empty; add one entry per story sentence (${read.length}).`]
  if (entries.length !== read.length) {
    return [`${id}: sentences has ${entries.length} entries; the story has ${read.length} sentences.`]
  }
  const issues: string[] = []
  entries.forEach((e, i) => {
    if (sentenceKey(String(e.italian ?? '')) !== sentenceKey(read[i])) {
      issues.push(`${id}: sentences[${i + 1}].italian "${e.italian ?? ''}" does not match story sentence ${i + 1} "${read[i]}".`)
    }
    if (!filled(e.english)) issues.push(`${id}: sentences[${i + 1}].english is empty.`)
  })
  return issues
}

/** Rule breaks in a day's drafts; empty when the day is ready for the owner. */
export function checkDayDrafts(docs: Record<string, any>[], plan: Plan, day: PlanDay): string[] {
  const issues: string[] = []
  const ids = docIds(plan.region, day.number)
  const byId = new Map(docs.map((d) => [d._id as string, d]))
  for (const d of docs) {
    if (d.status === 'approved') issues.push(`${d._id}: a draft must not be approved; only the owner approves.`)
  }

  const dayDoc = byId.get(draftId(ids.day))
  if (!dayDoc) {
    issues.push(`${draftId(ids.day)}: missing.`)
  } else {
    if (!filled(dayDoc.goalEn)) issues.push(`${dayDoc._id}: goalEn is empty.`)
    if (!String(dayDoc.grammarFocus ?? '').trim()) issues.push(`${dayDoc._id}: grammarFocus is empty.`)
    if (!String(dayDoc.noticeQuestion ?? '').trim()) issues.push(`${dayDoc._id}: noticeQuestion is empty.`)
    const rule = String(dayDoc.noticeRule ?? '')
    if (!rule.trim()) issues.push(`${dayDoc._id}: noticeRule is empty.`)
    else if (sentences(rule) > 3) issues.push(`${dayDoc._id}: noticeRule must be at most 3 sentences.`)
    const bridge = String(dayDoc.bridge ?? '').trim()
    if (!bridge) issues.push(`${dayDoc._id}: bridge is empty.`)
    else if (bridge.length > MAX_BRIDGE_CHARS) {
      issues.push(`${dayDoc._id}: bridge is ${bridge.length} characters; it must be at most ${MAX_BRIDGE_CHARS}.`)
    }
    type Pattern = { italian?: string; english?: string; variantItalian?: string; variantEnglish?: string }
    const patterns = (dayDoc.patterns ?? []) as Pattern[]
    if (patterns.filter((p) => p.italian?.trim() && p.english?.trim()).length < 2) {
      issues.push(`${dayDoc._id}: patterns needs at least 2 complete items.`)
    }
    for (const p of patterns) {
      for (const f of ['variantItalian', 'variantEnglish'] as const) {
        if (!filled(p[f])) issues.push(`${dayDoc._id}: pattern "${p.italian ?? ''}" has no ${f}.`)
      }
    }
    const chat = byId.get(draftId(ids.chat))
    if (chat) {
      const phrases = new Set(((chat.targetPhrases ?? []) as string[]).map(norm))
      for (const p of patterns) {
        if (p.italian && !phrases.has(norm(p.italian))) {
          issues.push(`${chat._id}: targetPhrases must include the pattern "${p.italian}".`)
        }
      }
    }
  }

  const story = byId.get(draftId(ids.story))
  if (!story) {
    issues.push(`${draftId(ids.story)}: missing.`)
  } else {
    const body = String(story.body ?? '')
    const dayWords = new Set(wordIdsOf(day))
    const marked = new Set([...body.matchAll(STORY_MARKER)].map((m) => m[1]))
    for (const id of marked) if (!dayWords.has(id)) issues.push(`${story._id}: marker ${id} is not a day word.`)
    for (const id of dayWords) if (!marked.has(id)) issues.push(`${story._id}: day word ${id} is not marked in the story.`)
    const n = countStoryWords(body)
    if (n < MIN_STORY_WORDS || n > MAX_STORY_WORDS) {
      issues.push(`${story._id}: ${n} words; the story must have ${MIN_STORY_WORDS}-${MAX_STORY_WORDS}.`)
    }
    issues.push(...sentenceIssues(story._id, body, (story.sentences ?? []) as { italian?: string; english?: string }[]))
  }

  for (const d of docs.filter((x) => x._type === 'word')) {
    const ipa = String(d.ipa ?? '')
    if (!/^\/.+\/$/.test(ipa)) issues.push(`${d._id}: ipa must be between slashes.`)
    if (ipa.includes('ː')) issues.push(`${d._id}: ipa marks a long vowel (ː); Italian IPA here marks stress and geminates only.`)
  }
  return issues
}

/** Writes corrected drafts back. Same guards as generate: drafts.* only, never approved. */
export async function putDayDrafts(store: ContentStore, docs: Record<string, any>[]): Promise<void> {
  const clean = docs.map((d) => {
    const copy: Record<string, any> = { ...d }
    for (const f of SYSTEM_FIELDS) delete copy[f]
    return copy as SanityDoc
  })
  await writeDrafts(store, clean, [])
}

async function main() {
  const [command] = process.argv.slice(2)
  const store = createStore()
  if (command === 'put') {
    const file = resolve(process.cwd(), arg('file'))
    const docs = JSON.parse(await readFile(file, 'utf8')) as Record<string, any>[]
    await putDayDrafts(store, docs)
    console.log(`Wrote ${docs.length} drafts from ${file}.`)
    return
  }
  const region = arg('region')
  const dayNumber = Number(arg('day'))
  const plan = await loadPlan(resolve(process.cwd(), optArg('plan') ?? `plans/${region}.yaml`))
  const day = planDay(plan, dayNumber)
  const docs = await getDayDrafts(store, plan, day)
  if (command === 'get') {
    const dir = join(RUNS_DIR, 'editor')
    await mkdir(dir, { recursive: true })
    const file = join(dir, `${region}-${dayNumber}.json`)
    await writeFile(file, JSON.stringify(docs, null, 2) + '\n')
    console.log(`Saved ${docs.length} drafts to ${file}.`)
  } else if (command === 'check') {
    const issues = checkDayDrafts(docs, plan, day)
    for (const i of issues) console.log(`- ${i}`)
    console.log(issues.length ? `${issues.length} issue(s).` : 'No rule issues found.')
    if (issues.length) process.exitCode = 1
  } else {
    throw new Error('Usage: editor get|check --region <r> --day <n> [--plan <file>] | editor put --file <file>')
  }
}

if (isMain(fileURLToPath(import.meta.url))) await main()
