import type { DayCost, SuccessMetrics } from './compute'

export interface ReportInput {
  from: string
  to: string
  cost: DayCost[]
  success: SuccessMetrics
  generatedAt: string
}

const esc = (s: string) =>
  s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

export const usd = (n: number): string =>
  new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(n)

const pct = (n: number): string => `${(n * 100).toFixed(0)}%`

function successSection(s: SuccessMetrics): string {
  const rate =
    s.completionRate === null
      ? '<p class="nodata">No data yet: no A0 learner started Rome day 1 in this period.</p>'
      : `<p class="big">${pct(s.completionRate)}</p>
         <p>${s.a0Completed3} of ${s.a0Started} A0 learners who started Rome day 1 finished days 1, 2 and 3.</p>`
  let flow: string
  if (s.medianFlowMinutes === null) {
    flow = '<p class="nodata">No data yet: no finished day in this period.</p>'
  } else {
    const ok = s.meetsFlowTarget === true
    flow = `<p class="big ${ok ? 'pass' : 'fail'}">${s.medianFlowMinutes.toFixed(1)} min
      <span class="badge ${ok ? 'pass' : 'fail'}">${ok ? 'PASS' : 'FAIL'}: target is ${s.targetMinutes} min or less</span></p>
      <p>Median over ${s.flowSamples} finished days.${
        s.excludedOutliers
          ? ` ${s.excludedOutliers} day(s) excluded because they took more than 3 hours (or had unusable times).`
          : ''
      }</p>`
  }
  if (s.excludedUnknownTimezone) {
    flow += `<p class="note">Excluded (unknown timezone): ${s.excludedUnknownTimezone} finished day(s) from learners whose phone timezone was not recorded properly.</p>`
  }
  return `<section>
  <h2>Is the product working?</h2>
  <h3>Learners who finished Rome's first 3 days</h3>
  ${rate}
  <h3>Typical length of one daily flow</h3>
  ${flow}
  <p class="note">This duration is wall-clock time from opening the day to finishing it, so it includes any breaks the learner took.</p>
</section>`
}

export function renderReport(r: ReportInput): string {
  const total = r.cost.reduce((a, d) => a + d.totalUsd, 0)
  const rows = r.cost
    .map(
      (d) => `<tr><td>${esc(d.date)}</td><td>${d.users}</td><td>${usd(d.totalUsd)}</td>
<td>${usd(d.meanPerUserUsd)}</td><td>${usd(d.medianPerUserUsd)}</td>
<td>${usd(d.voiceUsd)}</td><td>${usd(d.llmUsd)}</td><td>${usd(d.ttsUsd)}</td></tr>`,
    )
    .join('\n')
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Viaggio cost report ${esc(r.from)} to ${esc(r.to)}</title>
<style>
body{font-family:-apple-system,Helvetica,Arial,sans-serif;max-width:860px;margin:2rem auto;padding:0 1rem;color:#222}
table{border-collapse:collapse;width:100%}th,td{padding:.4rem .6rem;border-bottom:1px solid #ddd;text-align:right}
th:first-child,td:first-child{text-align:left}
.big{font-size:2rem;font-weight:700;margin:.2rem 0}.note,.nodata{color:#666}
.badge{font-size:1rem;padding:.15rem .6rem;border-radius:1rem;margin-left:.6rem;color:#fff}
.pass{color:#1a7f37}.fail{color:#b42318}.badge.pass{background:#1a7f37;color:#fff}.badge.fail{background:#b42318;color:#fff}
.how{background:#f4f1ea;padding:1rem;border-radius:.5rem}
</style></head><body>
<h1>Viaggio: AI cost and success report</h1>
<p>${esc(r.from)} to ${esc(r.to)}. Generated ${esc(r.generatedAt)}.</p>
<div class="how"><h2>How to read this</h2>
<p>The first part shows what the AI cost us, per day, in US dollars. "Per learner" means the cost of one person's use on that day; the median is the middle learner (it ignores a few heavy users), the average is the total divided by learners. Voice is the Giulia phone-style chats, LLM is the text intelligence behind them, and TTS is spoken audio generated from text. The second part shows whether the product works: how many beginners stick with it for three days, and how long a daily lesson takes. Green means the target is met, red means it is not.</p></div>
<section>
<h2>AI cost per day</h2>
<p class="big">${usd(total)} <span class="note">total in this period</span></p>
<table><thead><tr><th>Day</th><th>Learners</th><th>Total</th><th>Average per learner</th><th>Median per learner</th><th>Voice</th><th>LLM</th><th>TTS</th></tr></thead>
<tbody>
${rows}
</tbody></table>
</section>
${successSection(r.success)}
</body></html>
`
}
