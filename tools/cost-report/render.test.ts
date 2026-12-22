import { describe, expect, it } from 'vitest'
import { renderReport } from './render'
import { computeCostByDay, computeSuccess } from './compute'

describe('renderReport', () => {
  const cost = computeCostByDay(
    [{ date: '2027-01-01', uid: 'a', usd: 1.5, usdByKind: { voice_minutes: 1, llm_tokens: 0.4, tts_chars: 0.1 } }],
    '2027-01-01',
    '2027-01-02',
  )
  const html = (success = computeSuccess([], '2027-01-01', '2027-01-02')) =>
    renderReport({ from: '2027-01-01', to: '2027-01-02', cost, success, generatedAt: '2027-01-03' })

  it('is a self-contained page with a how-to-read paragraph and USD figures', () => {
    const h = html()
    expect(h).toContain('<!doctype html>')
    expect(h).toContain('How to read this')
    expect(h).toContain('$1.50')
    expect(h).not.toMatch(/<script|<link/)
  })

  it('shows no data instead of a number when nobody started', () => {
    expect(html()).toContain('No data yet')
  })

  it('highlights pass and fail on the 15 minute target', () => {
    const mk = (m: number) =>
      computeSuccess(
        [
          {
            uid: 'x',
            measuredLevel: 'a0',
            timezone: 'UTC',
            days: { 'rome-1': { startedAtMs: Date.UTC(2027, 0, 2, 9), completedAtLocal: `2027-01-02T09:${String(m).padStart(2, '0')}:00.000` } },
          },
        ],
        '2027-01-01',
        '2027-01-07',
      )
    expect(html(mk(10))).toContain('class="big pass"')
    expect(html(mk(40))).toContain('class="big fail"')
  })

  it('shows the count of days excluded for an unknown timezone', () => {
    const success = {
      ...computeSuccess([], '2027-01-01', '2027-01-02'),
      medianFlowMinutes: 10,
      meetsFlowTarget: true,
      flowSamples: 3,
      excludedUnknownTimezone: 2,
    }
    expect(html(success)).toContain('Excluded (unknown timezone): 2')
  })
})
