// Approved lesson content for chat sessions, read from Sanity's public CDN
// API (same dataset and "approved only" rule as the app's GROQ queries).
import type { Scenario, SessionConcept, TargetWord } from './prompt.js'

export interface ContentSource {
  /** The approved chat scenario of `dayId` (`rome-2`), or null. */
  dailyScenario(dayId: string): Promise<Scenario | null>
  /** An approved word by `wordId` (`w_caffe`), or null. */
  word(wordId: string): Promise<TargetWord | null>
}

const APPROVED = 'status == "approved"'

export const DAILY_SCENARIO_QUERY = `*[_type == "day" && ${APPROVED} && region->slug.current == $region && number == $number][0]{
  grammarFocus,
  "concepts": concepts[@->${APPROVED}]->{ "id": conceptId, name, ruleEn },
  "chat": select(chatScenario->${APPROVED} => chatScenario->{
    "gattoRole": giuliaRole, userTask, targetPhrases,
    "targetWords": targetWords[]->[${APPROVED}]{ "id": wordId, italian, english },
    "cultureNotes": cultureNotes[]->[${APPROVED}]{ title, body }
  })
}`.replace(/\s+/g, ' ')

/**
 * True when an approved day teaches `$text` as a pattern (or as a pattern's
 * variant), exactly as stored. Used to voice lesson patterns: the server
 * never voices text that is not approved content.
 */
export const APPROVED_PATTERN_QUERY =
  `count(*[_type == "day" && ${APPROVED} && ($text in patterns[].italian || $text in patterns[].variantItalian)]) > 0`

/** Approved lesson patterns, for voicing them (see `lesson/voicePattern.ts`). */
export interface PatternSource {
  isApprovedPattern(text: string): Promise<boolean>
}

export const WORD_QUERY =`*[_type == "word" && ${APPROVED} && wordId == $id][0]{ "id": wordId, italian, english }`

export function parseDayId(dayId: string): { region: string; number: number } | null {
  const m = /^([a-z0-9-]+)-(\d+)$/.exec(dayId)
  return m ? { region: m[1], number: Number(m[2]) } : null
}

type Fetch = (url: string) => Promise<{ ok: boolean; status: number; json(): Promise<unknown> }>

export class SanityContentSource implements ContentSource, PatternSource {
  constructor(
    private readonly projectId: string,
    private readonly dataset: string,
    private readonly fetchImpl: Fetch = fetch,
  ) {}

  static readonly apiVersion = 'v2025-02-19'

  private async query(groq: string, params: Record<string, string | number>): Promise<unknown> {
    const url = new URL(
      `https://${this.projectId}.apicdn.sanity.io/${SanityContentSource.apiVersion}/data/query/${this.dataset}`,
    )
    url.searchParams.set('query', groq)
    for (const [k, v] of Object.entries(params)) url.searchParams.set(`$${k}`, JSON.stringify(v))
    const res = await this.fetchImpl(url.toString())
    if (!res.ok) throw new Error(`Sanity query failed: ${res.status}`)
    return ((await res.json()) as { result?: unknown }).result ?? null
  }

  async dailyScenario(dayId: string): Promise<Scenario | null> {
    const key = parseDayId(dayId)
    if (!key) return null
    const r = (await this.query(DAILY_SCENARIO_QUERY, key)) as {
      grammarFocus?: unknown
      concepts?: unknown
      chat?: Record<string, unknown> | null
    } | null
    const c = r?.chat
    if (!c || typeof c.gattoRole !== 'string' || typeof c.userTask !== 'string') return null
    return {
      gattoRole: c.gattoRole,
      userTask: c.userTask,
      targetPhrases: ((c.targetPhrases as unknown[]) ?? []).filter((p): p is string => typeof p === 'string'),
      targetWords: ((c.targetWords as TargetWord[]) ?? []).filter((w) => w && typeof w.id === 'string'),
      cultureNotes: ((c.cultureNotes as { title: string; body: string }[]) ?? []).filter(
        (n) => n && typeof n.body === 'string',
      ),
      ...(typeof r?.grammarFocus === 'string' && r.grammarFocus.trim() ? { grammarFocus: r.grammarFocus.trim() } : {}),
      concepts: (Array.isArray(r?.concepts) ? r.concepts : []).filter(
        (k): k is SessionConcept =>
          typeof k?.id === 'string' && typeof k?.name === 'string' && typeof k?.ruleEn === 'string',
      ),
    }
  }

  async isApprovedPattern(text: string): Promise<boolean> {
    return (await this.query(APPROVED_PATTERN_QUERY, { text })) === true
  }

  async word(wordId: string): Promise<TargetWord | null> {
    const w = (await this.query(WORD_QUERY, { id: wordId })) as TargetWord | null
    return w && typeof w.id === 'string' ? w : null
  }
}
