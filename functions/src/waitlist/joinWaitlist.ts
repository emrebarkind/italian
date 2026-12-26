// The launch waiting list: the website posts an email address, we keep it once.
import { createHash } from 'node:crypto'
import { Timestamp, type Firestore } from 'firebase-admin/firestore'

const MAX_EMAIL = 254
const EMAIL = /^[^\s@<>"(),;:\\]+@[^\s@<>"(),;:\\]+\.[^\s@<>"(),;:\\.]{2,}$/
const ALREADY_EXISTS = 6

export interface WaitlistDeps {
  db: Firestore
  now: () => Date
  /** False when this caller has asked too often. */
  allow: (ip: string) => boolean
}

export interface WaitlistResult {
  status: number
  body: { ok: true } | { error: 'method' | 'invalid-email' | 'too-many' }
}

/** One document per address, so signing up twice changes nothing. */
export const waitlistId = (email: string) => createHash('sha256').update(email).digest('hex')

function tidyEmail(value: unknown): string | null {
  if (typeof value !== 'string') return null
  const email = value.trim().toLowerCase()
  return email.length <= MAX_EMAIL && EMAIL.test(email) ? email : null
}

export async function joinWaitlist(
  { db, now, allow }: WaitlistDeps,
  req: { method: string; ip: string; body: unknown },
): Promise<WaitlistResult> {
  if (req.method !== 'POST') return { status: 405, body: { error: 'method' } }
  if (!allow(req.ip)) return { status: 429, body: { error: 'too-many' } }
  const body = (req.body && typeof req.body === 'object' ? req.body : {}) as Record<string, unknown>
  const email = tidyEmail(body.email)
  if (!email) return { status: 400, body: { error: 'invalid-email' } }
  // People never see this field; only bots fill it.
  if (body.website) return { status: 200, body: { ok: true } }
  try {
    await db.doc(`waitlist/${waitlistId(email)}`).create({ email, createdAt: Timestamp.fromDate(now()) })
  } catch (error) {
    // Same answer as a first sign-up: nobody can test who is on the list.
    if ((error as { code?: unknown }).code !== ALREADY_EXISTS) throw error
  }
  return { status: 200, body: { ok: true } }
}

/** A small per-instance brake on repeated calls; it keeps no address on disk. */
export function createRateLimit({ max, windowMs, now }: { max: number; windowMs: number; now: () => number }) {
  let start = now()
  let counts = new Map<string, number>()
  return (key: string): boolean => {
    if (now() - start >= windowMs) {
      start = now()
      counts = new Map()
    }
    const count = (counts.get(key) ?? 0) + 1
    counts.set(key, count)
    return count <= max
  }
}
