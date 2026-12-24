// Fits BKT to the real evidence log (Phase 4). Needs admin access to the
// project (gcloud application-default credentials):
//   cd functions && GOOGLE_CLOUD_PROJECT=viaggio-dev-4b2fe node node_modules/vitest/vitest.mjs run -c vitest.eval.config.ts eval/calibrate.eval.ts
// Prints the fitted parameters; copy them into src/learner/mastery.ts BKT
// when `fitted` is true.
import { initializeApp } from 'firebase-admin/app'
import { getFirestore } from 'firebase-admin/firestore'
import { it } from 'vitest'
import { fitBkt } from '../src/learner/calibrate.js'

it('fits BKT to concept_evidence', async () => {
  initializeApp()
  const snap = await getFirestore().collectionGroup('concept_evidence').get()
  const byLearnerConcept = new Map<string, { at: number; order: number; ok: boolean }[]>()
  for (const d of snap.docs) {
    const uid = d.ref.parent.parent?.id ?? '?'
    const key = `${uid}/${d.get('conceptId')}`
    const list = byLearnerConcept.get(key) ?? []
    list.push({ at: d.get('at')?.toMillis?.() ?? 0, order: d.get('order') ?? 0, ok: d.get('outcome') === 'correct_use' })
    byLearnerConcept.set(key, list)
  }
  const sequences = [...byLearnerConcept.values()].map((l) =>
    l.sort((a, b) => a.at - b.at || a.order - b.order).map((x) => x.ok),
  )
  console.log(JSON.stringify(fitBkt(sequences), null, 2))
}, 600_000)
