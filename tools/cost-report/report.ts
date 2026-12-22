// Usage: npm --prefix tools/cost-report run report -- --from YYYY-MM-DD --to YYYY-MM-DD [--project <id> | --emulator]
import { mkdirSync, writeFileSync } from 'node:fs'
import { parseArgs } from 'node:util'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { computeCostByDay, computeSuccess } from './compute'
import { connect, loadCosts, loadProgress } from './load'
import { renderReport } from './render'

const DATE = /^\d{4}-\d{2}-\d{2}$/

export function parseCli(argv: string[]) {
  const { values } = parseArgs({
    args: argv,
    options: {
      from: { type: 'string' },
      to: { type: 'string' },
      project: { type: 'string' },
      emulator: { type: 'boolean', default: false },
    },
  })
  if (!values.from || !values.to || !DATE.test(values.from) || !DATE.test(values.to)) {
    throw new Error('Both --from and --to are required, as YYYY-MM-DD.')
  }
  if (values.from > values.to) throw new Error('--from must not be after --to.')
  return { from: values.from, to: values.to, project: values.project, emulator: values.emulator }
}

async function main() {
  const o = parseCli(process.argv.slice(2))
  const db = connect({ project: o.project, emulator: o.emulator })
  const [costs, users] = await Promise.all([loadCosts(db, o.from, o.to), loadProgress(db)])
  const html = renderReport({
    from: o.from,
    to: o.to,
    cost: computeCostByDay(costs, o.from, o.to),
    success: computeSuccess(users, o.from, o.to),
    generatedAt: new Date().toISOString().slice(0, 10),
  })
  // Resolve from the repo root (tools/cost-report/../..), not the caller's cwd.
  const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..')
  const out = resolve(root, 'reports', `cost-${o.to}.html`)
  mkdirSync(dirname(out), { recursive: true })
  writeFileSync(out, html)
  console.log(`Wrote ${out}`)
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  main().catch((e) => {
    console.error(e instanceof Error ? e.message : e)
    process.exit(1)
  })
}
