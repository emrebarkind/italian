// Pure report math. No I/O: load.ts reads Firestore, render.ts draws HTML.

export const FLOW_TARGET_MINUTES = 15
/** Wall-clock spans longer than this are treated as "left the app open". */
export const FLOW_OUTLIER_HOURS = 3
export const COHORT_LEVEL = 'a0'
export const FIRST_DAYS = ['rome-1', 'rome-2', 'rome-3']

export interface CostRecord {
  /** Ledger day, yyyy-mm-dd. */
  date: string
  uid: string
  usd: number
  usdByKind: { voice_minutes?: number; llm_tokens?: number; tts_chars?: number }
}

export interface DayCost {
  date: string
  users: number
  totalUsd: number
  meanPerUserUsd: number
  medianPerUserUsd: number
  voiceUsd: number
  llmUsd: number
  ttsUsd: number
}

export interface DayDoc {
  /** Server timestamp of `startDay`, epoch ms. */
  startedAtMs?: number
  /** Local ISO string from `completeDay` (no offset). */
  completedAtLocal?: string
}

export interface UserProgress {
  uid: string
  /** The level now: passing a level exam raises it. */
  measuredLevel?: string
  /** The level the learner started at; missing on older profiles. */
  placementLevel?: string
  /** IANA zone stored on the profile; UTC when missing or invalid. */
  timezone?: string
  days: Record<string, DayDoc>
}

export interface SuccessMetrics {
  a0Started: number
  a0Completed3: number
  /** a0Completed3 / a0Started; null when nobody started. */
  completionRate: number | null
  flowSamples: number
  excludedOutliers: number
  /** Completed days skipped because the learner's timezone is not an IANA zone. */
  excludedUnknownTimezone: number
  medianFlowMinutes: number | null
  targetMinutes: number
  meetsFlowTarget: boolean | null
}

export function median(values: number[]): number | null {
  if (values.length === 0) return null
  const s = [...values].sort((a, b) => a - b)
  const mid = Math.floor(s.length / 2)
  return s.length % 2 ? s[mid] : (s[mid - 1] + s[mid]) / 2
}

/** Inclusive list of yyyy-mm-dd dates. */
export function dateRange(from: string, to: string): string[] {
  const out: string[] = []
  const end = Date.parse(`${to}T00:00:00Z`)
  for (let t = Date.parse(`${from}T00:00:00Z`); t <= end; t += 86_400_000) {
    out.push(new Date(t).toISOString().slice(0, 10))
  }
  return out
}

export function computeCostByDay(records: CostRecord[], from: string, to: string): DayCost[] {
  return dateRange(from, to).map((date) => {
    const day = records.filter((r) => r.date === date)
    const totals = day.map((r) => r.usd)
    const total = totals.reduce((a, b) => a + b, 0)
    const sum = (k: 'voice_minutes' | 'llm_tokens' | 'tts_chars') =>
      day.reduce((a, r) => a + (r.usdByKind[k] ?? 0), 0)
    return {
      date,
      users: day.length,
      totalUsd: total,
      meanPerUserUsd: day.length ? total / day.length : 0,
      medianPerUserUsd: median(totals) ?? 0,
      voiceUsd: sum('voice_minutes'),
      llmUsd: sum('llm_tokens'),
      ttsUsd: sum('tts_chars'),
    }
  })
}

const LOCAL_RE = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)(?:\.(\d+))?/

/**
 * True for a real IANA zone. Abbreviations such as "CET" (the onboarding
 * fallback) are not reliable offsets, so they do not count.
 */
export function isIanaZone(tz: string | undefined): tz is string {
  if (!tz) return false
  try {
    new Intl.DateTimeFormat('en-US', { timeZone: tz })
    return tz === 'UTC' || tz.includes('/')
  } catch {
    return false
  }
}

function validZone(tz: string | undefined): string {
  return isIanaZone(tz) ? tz : 'UTC'
}

/** Offset (ms) of [tz] from UTC at instant [ms]. */
function offsetMs(tz: string, ms: number): number {
  const p = new Intl.DateTimeFormat('en-US', {
    timeZone: tz,
    hourCycle: 'h23',
    year: 'numeric',
    month: 'numeric',
    day: 'numeric',
    hour: 'numeric',
    minute: 'numeric',
    second: 'numeric',
  }).formatToParts(new Date(ms))
  const g = (t: string) => Number(p.find((x) => x.type === t)!.value)
  const asUtc = Date.UTC(g('year'), g('month') - 1, g('day'), g('hour'), g('minute'), g('second'))
  return asUtc - Math.floor(ms / 1000) * 1000
}

/** Turns a zone-less local ISO string in [timezone] into an epoch-ms instant. */
export function localToInstantMs(local: string, timezone: string | undefined): number {
  const m = LOCAL_RE.exec(local)
  if (!m) return NaN
  const ms = m[7] ? Number(m[7].padEnd(3, '0').slice(0, 3)) : 0
  const asIf = Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6], ms)
  const tz = validZone(timezone)
  let instant = asIf - offsetMs(tz, asIf)
  instant = asIf - offsetMs(tz, instant) // re-evaluate across DST changes
  return instant
}

function localDate(ms: number, timezone: string | undefined): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: validZone(timezone),
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date(ms))
}

export function computeSuccess(users: UserProgress[], from: string, to: string): SuccessMetrics {
  const startedInRange = (u: UserProgress, dayId: string): boolean => {
    const ms = u.days[dayId]?.startedAtMs
    if (ms === undefined) return false
    const d = localDate(ms, u.timezone)
    return d >= from && d <= to
  }

  const cohort = users.filter(
    (u) => (u.placementLevel ?? u.measuredLevel)?.toLowerCase() === COHORT_LEVEL && startedInRange(u, 'rome-1'),
  )
  const completed3 = cohort.filter((u) => FIRST_DAYS.every((id) => u.days[id]?.completedAtLocal))

  const minutes: number[] = []
  let excluded = 0
  let unknownTz = 0
  for (const u of users) {
    for (const d of Object.values(u.days)) {
      if (d.startedAtMs === undefined || !d.completedAtLocal) continue
      if (!isIanaZone(u.timezone)) {
        // The local completion time cannot be placed on the timeline.
        unknownTz++
        continue
      }
      const sd = localDate(d.startedAtMs, u.timezone)
      if (sd < from || sd > to) continue
      const span = localToInstantMs(d.completedAtLocal, u.timezone) - d.startedAtMs
      if (!Number.isFinite(span) || span < 0 || span > FLOW_OUTLIER_HOURS * 3_600_000) {
        excluded++
        continue
      }
      minutes.push(span / 60_000)
    }
  }
  const med = median(minutes)
  return {
    a0Started: cohort.length,
    a0Completed3: completed3.length,
    completionRate: cohort.length ? completed3.length / cohort.length : null,
    flowSamples: minutes.length,
    excludedOutliers: excluded,
    excludedUnknownTimezone: unknownTz,
    medianFlowMinutes: med,
    targetMinutes: FLOW_TARGET_MINUTES,
    meetsFlowTarget: med === null ? null : med <= FLOW_TARGET_MINUTES,
  }
}
