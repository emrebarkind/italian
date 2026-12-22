// Loads prompts/*.md and fills {{placeholders}}.
import { readFile } from 'node:fs/promises'
import { stringify } from 'yaml'
import type { Plan, PlanDay } from './plan'
import { wordIdsOf } from './plan'

const DIR = new URL('./prompts/', import.meta.url)

export function render(template: string, vars: Record<string, string>): string {
  const out = template.replace(/\{\{(\w+)\}\}/g, (m, k: string) => {
    if (!(k in vars)) throw new Error(`Prompt placeholder {{${k}}} has no value.`)
    return vars[k]
  })
  return out
}

export async function loadPrompt(name: 'draft-day' | 'review-day', vars: Record<string, string>): Promise<string> {
  return render(await readFile(new URL(`${name}.md`, DIR), 'utf8'), vars)
}

/** The plan entry as the models see it, with each word's id. */
export function dayBrief(plan: Plan, day: PlanDay): string {
  const ids = wordIdsOf(day)
  const entry = {
    region: plan.region,
    cefr: plan.cefr,
    ...day,
    targetWords: day.targetWords.map((w, i) => ({ id: ids[i], italian: w.italian, english: w.english })),
  }
  return `<plan_entry>\n${stringify(entry).trim()}\n</plan_entry>\n\nDay word ids: ${ids.join(', ')}`
}
