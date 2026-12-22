// ElevenLabs webhook signature, as implemented by the official SDK
// (@elevenlabs/elevenlabs-js 2.86.0, wrapper/webhooks.js `constructEvent`):
// header `ElevenLabs-Signature: t=<unix secs>,v0=<hex HMAC-SHA256(secret,
// "<t>.<raw body>")>`, rejected when the timestamp is more than 30 min old.
import { createHmac, timingSafeEqual } from 'node:crypto'

export const SIGNATURE_TOLERANCE_MS = 30 * 60 * 1000

export function verifyElevenLabsSignature(
  rawBody: string,
  header: string | undefined,
  secret: string,
  nowMs: number,
): boolean {
  if (!header || !secret) return false
  const parts = header.split(',').map((p) => p.trim())
  const t = parts.find((p) => p.startsWith('t='))?.slice(2)
  const v0 = parts.find((p) => p.startsWith('v0='))?.slice(3)
  if (!t || !v0 || !/^\d+$/.test(t) || !/^[0-9a-f]{64}$/i.test(v0)) return false
  if (Number(t) * 1000 < nowMs - SIGNATURE_TOLERANCE_MS) return false
  const expected = createHmac('sha256', secret).update(`${t}.${rawBody}`).digest()
  return timingSafeEqual(expected, Buffer.from(v0, 'hex'))
}
