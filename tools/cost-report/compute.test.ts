import { describe, expect, it } from 'vitest'
import {
  computeCostByDay,
  computeSuccess,
  localToInstantMs,
  median,
  type CostRecord,
  type UserProgress,
} from './compute'

const cost = (date: string, uid: string, voice: number, llm: number, tts: number): CostRecord => ({
  date,
  uid,
  usd: voice + llm + tts,
  usdByKind: { voice_minutes: voice, llm_tokens: llm, tts_chars: tts },
})

describe('median', () => {
  it('handles odd, even and empty', () => {
    expect(median([3, 1, 2])).toBe(2)
    expect(median([4, 1, 2, 3])).toBe(2.5)
    expect(median([])).toBeNull()
  })
})

describe('computeCostByDay', () => {
  const rows = computeCostByDay(
    [
      cost('2027-01-01', 'a', 0.4, 0.05, 0.01),
      cost('2027-01-01', 'b', 0.08, 0.02, 0),
      cost('2027-01-01', 'c', 0.0, 0.3, 0),
      cost('2027-01-03', 'a', 0.16, 0.04, 0),
    ],
    '2027-01-01',
    '2027-01-03',
  )

  it('lists every date in range, including quiet ones', () => {
    expect(rows.map((r) => r.date)).toEqual(['2027-01-01', '2027-01-02', '2027-01-03'])
    expect(rows[1]).toMatchObject({ users: 0, totalUsd: 0, meanPerUserUsd: 0, medianPerUserUsd: 0 })
  })

  it('computes total, per-user mean and median, and the breakdown', () => {
    const d = rows[0]
    expect(d.users).toBe(3)
    expect(d.totalUsd).toBeCloseTo(0.86)
    expect(d.meanPerUserUsd).toBeCloseTo(0.86 / 3)
    expect(d.medianPerUserUsd).toBeCloseTo(0.3) // 0.46, 0.10, 0.30 -> 0.30
    expect(d.voiceUsd).toBeCloseTo(0.48)
    expect(d.llmUsd).toBeCloseTo(0.37)
    expect(d.ttsUsd).toBeCloseTo(0.01)
  })

  it('ignores records outside the range', () => {
    const r = computeCostByDay([cost('2026-12-31', 'a', 1, 1, 1)], '2027-01-01', '2027-01-01')
    expect(r[0].totalUsd).toBe(0)
  })
})

describe('localToInstantMs', () => {
  it('converts a local ISO string in an IANA zone to an instant', () => {
    // Rome is UTC+1 in January, UTC+2 in July.
    expect(localToInstantMs('2027-01-10T10:00:00.000', 'Europe/Rome')).toBe(Date.UTC(2027, 0, 10, 9))
    expect(localToInstantMs('2027-07-10T10:00:00.000', 'Europe/Rome')).toBe(Date.UTC(2027, 6, 10, 8))
  })
  it('treats a missing or invalid zone as UTC', () => {
    expect(localToInstantMs('2027-01-10T10:00:00', undefined)).toBe(Date.UTC(2027, 0, 10, 10))
    expect(localToInstantMs('2027-01-10T10:00:00', 'CET')).toBe(Date.UTC(2027, 0, 10, 10))
  })
})

const user = (
  uid: string,
  level: string,
  days: Record<string, { start?: string; done?: string }>,
  timezone: string | undefined = 'UTC',
): UserProgress => ({
  uid,
  measuredLevel: level,
  timezone,
  days: Object.fromEntries(
    Object.entries(days).map(([id, d]) => [
      id,
      {
        startedAtMs: d.start ? Date.parse(d.start) : undefined,
        completedAtLocal: d.done,
      },
    ]),
  ),
})

describe('unknown timezones', () => {
  it('are left out of flow samples and counted, not read as UTC', () => {
    const day = { 'rome-1': { start: '2027-01-02T08:00:00Z', done: '2027-01-02T09:15:00.000' } }
    const r = computeSuccess(
      [user('cet', 'a0', day, 'CET'), user('none', 'a0', day, ''), user('ok', 'a0', day, 'Europe/Rome')],
      '2027-01-01',
      '2027-01-07',
    )
    expect(r.excludedUnknownTimezone).toBe(2)
    expect(r.flowSamples).toBe(1)
    expect(r.medianFlowMinutes).toBe(15) // 09:15 Rome = 08:15Z
  })
})

describe('computeSuccess', () => {
  const fullThree = (base: string) => ({
    'rome-1': { start: `${base}T09:00:00Z`, done: `${base}T09:10:00.000` },
    'rome-2': { start: `${base}T09:00:00Z`, done: `${base}T09:12:00.000` },
    'rome-3': { start: `${base}T09:00:00Z`, done: `${base}T09:20:00.000` },
  })

  const users: UserProgress[] = [
    user('a', 'a0', fullThree('2027-01-02')), // finished 3 days
    user('b', 'a0', {
      'rome-1': { start: '2027-01-02T09:00:00Z', done: '2027-01-02T09:15:00.000' },
      'rome-2': { start: '2027-01-03T09:00:00Z' },
    }), // dropped
    user('c', 'a0', { 'rome-1': { start: '2027-01-04T09:00:00Z' } }), // dropped
    user('d', 'a1', fullThree('2027-01-02')), // not A0: excluded from cohort
    user('e', 'a0', fullThree('2026-12-20')), // started before range
    user('f', 'a0', {}), // never started
  ]

  const s = computeSuccess(users, '2027-01-01', '2027-01-07')

  it('measures the share of A0 starters who completed rome-1..rome-3', () => {
    expect(s.a0Started).toBe(3)
    expect(s.a0Completed3).toBe(1)
    expect(s.completionRate).toBeCloseTo(1 / 3)
  })

  it('keeps A0 starters who have passed the A0 exam since', () => {
    const one = { 'rome-1': { start: '2027-01-02T09:00:00Z' } }
    const learners = Array.from({ length: 10 }, (_, i): UserProgress => ({
      // 0-3 finish three days; 0 and 1 are A1 by now.
      ...user(`u${i}`, i < 2 ? 'a1' : 'a0', i < 4 ? fullThree('2027-01-02') : one),
      placementLevel: 'a0',
    }))
    const r = computeSuccess(learners, '2027-01-01', '2027-01-07')
    expect(r.a0Started).toBe(10)
    expect(r.a0Completed3).toBe(4)
    expect(r.completionRate).toBeCloseTo(0.4)
  })

  it('leaves out a learner who started above A0, whatever the level reads now', () => {
    const r = computeSuccess(
      [{ ...user('x', 'a0', fullThree('2027-01-02')), placementLevel: 'b1' }],
      '2027-01-01',
      '2027-01-07',
    )
    expect(r.a0Started).toBe(0)
  })

  it('reads the current level of a profile without a starting level', () => {
    const r = computeSuccess(
      [user('old', 'A0', fullThree('2027-01-02')), user('older', 'a1', fullThree('2027-01-02'))],
      '2027-01-01',
      '2027-01-07',
    )
    expect(r.a0Started).toBe(1)
    expect(r.a0Completed3).toBe(1)
  })

  it('returns null rate when nobody started', () => {
    const r = computeSuccess([], '2027-01-01', '2027-01-07')
    expect(r.completionRate).toBeNull()
    expect(r.medianFlowMinutes).toBeNull()
    expect(r.meetsFlowTarget).toBeNull()
  })

  it('takes the median flow duration over completed days started in range', () => {
    // a: 10,12,20  b: 15  d: 10,12,20 -> sorted 10,10,12,12,15,20,20 -> 12
    expect(s.flowSamples).toBe(7)
    expect(s.medianFlowMinutes).toBe(12)
    expect(s.meetsFlowTarget).toBe(true)
  })

  it('flags the target as missed above 15 minutes', () => {
    const slow = computeSuccess(
      [user('x', 'a0', { 'rome-1': { start: '2027-01-02T09:00:00Z', done: '2027-01-02T09:40:00.000' } })],
      '2027-01-01',
      '2027-01-07',
    )
    expect(slow.medianFlowMinutes).toBe(40)
    expect(slow.meetsFlowTarget).toBe(false)
  })

  it('excludes wall-clock outliers over 3 hours and negative spans', () => {
    const r = computeSuccess(
      [
        user('x', 'a0', {
          'rome-1': { start: '2027-01-02T09:00:00Z', done: '2027-01-02T09:10:00.000' },
          'rome-2': { start: '2027-01-02T09:00:00Z', done: '2027-01-02T13:00:00.000' },
          'rome-3': { start: '2027-01-02T09:00:00Z', done: '2027-01-02T08:00:00.000' },
        }),
      ],
      '2027-01-01',
      '2027-01-07',
    )
    expect(r.flowSamples).toBe(1)
    expect(r.excludedOutliers).toBe(2)
    expect(r.medianFlowMinutes).toBe(10)
  })

  it('uses the user timezone when comparing local completion to the start instant', () => {
    const r = computeSuccess(
      [
        user(
          'x',
          'a0',
          { 'rome-1': { start: '2027-01-02T08:00:00Z', done: '2027-01-02T09:10:00.000' } },
          'Europe/Rome', // 09:10 Rome = 08:10Z -> 10 minutes
        ),
      ],
      '2027-01-01',
      '2027-01-07',
    )
    expect(r.medianFlowMinutes).toBe(10)
  })
})
