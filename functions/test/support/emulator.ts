// Admin SDK against the Firestore emulator (FIRESTORE_EMULATOR_HOST is set by
// `firebase emulators:exec`). A separate project id keeps these tests apart
// from the rules tests, which clear their own project.
import { randomUUID } from 'node:crypto'
import { getApps, initializeApp } from 'firebase-admin/app'
import { getFirestore, type Firestore } from 'firebase-admin/firestore'

export function testDb(): Firestore {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error('Run inside the Firestore emulator (see scripts/check.sh)')
  }
  if (getApps().length === 0) initializeApp({ projectId: 'demo-viaggio-functions' })
  return getFirestore()
}

export const uniqueUid = () => `u-${randomUUID()}`
