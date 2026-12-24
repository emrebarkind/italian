// The CEFR curriculum map (spec §2): levels, their grammar, and the units
// that teach it. Plans in plans/ must sit at their unit's level.
import { readFile } from 'node:fs/promises'
import { join } from 'node:path'
import { parse as parseYaml } from 'yaml'
import * as z from 'zod'

const LEVELS = ['A0', 'A1', 'A2', 'B1'] as const
export type CurriculumLevel = (typeof LEVELS)[number]

const Unit = z.object({
  id: z.string().regex(/^[a-z0-9-]+$/),
  name: z.string().trim().min(1),
  grammar: z.array(z.string().trim().min(1)).min(1),
  communication: z.string().trim().min(1),
  culture: z.array(z.string().trim().min(1)).min(1),
  dialectNote: z.string().trim().min(1).optional(),
})

const Curriculum = z
  .object({
    levels: z.array(
      z.object({
        cefr: z.enum(LEVELS),
        grammar: z.array(z.string().trim().min(1)).min(1),
        units: z.array(Unit),
      }),
    ),
  })
  .superRefine((c, ctx) => {
    const order = c.levels.map((l) => l.cefr).join(',')
    if (order !== LEVELS.join(',')) {
      ctx.addIssue({ code: 'custom', path: ['levels'], message: `levels must be ${LEVELS.join(', ')} in order` })
    }
    const ids = c.levels.flatMap((l) => l.units.map((u) => u.id))
    const dup = ids.find((id, i) => ids.indexOf(id) !== i)
    if (dup) ctx.addIssue({ code: 'custom', path: ['levels'], message: `unit ${dup} appears twice` })
  })

export type Curriculum = z.infer<typeof Curriculum>

export function parseCurriculum(yamlText: string): Curriculum {
  const r = Curriculum.safeParse(parseYaml(yamlText))
  if (!r.success) {
    const issues = r.error.issues.map((i) => `  - ${i.path.join('.') || '(root)'}: ${i.message}`).join('\n')
    throw new Error(`Invalid curriculum file:\n${issues}`)
  }
  return r.data
}

export async function loadCurriculum(path = join(__dirname, 'curriculum.yaml')): Promise<Curriculum> {
  return parseCurriculum(await readFile(path, 'utf8'))
}

/** The CEFR level a unit belongs to, or undefined if no level lists it. */
export function unitLevel(c: Curriculum, unitId: string): CurriculumLevel | undefined {
  return c.levels.find((l) => l.units.some((u) => u.id === unitId))?.cefr
}
