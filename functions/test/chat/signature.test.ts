import { createHmac } from 'node:crypto'
import { describe, expect, it } from 'vitest'
import { verifyElevenLabsSignature } from '../../src/chat/signature.js'

const secret = 'whsec_test'
const body = '{"type":"post_call_transcription"}'
const now = 1_766_400_000_000 // ms
const sign = (ts: number, b = body, s = secret) =>
  `t=${ts},v0=${createHmac('sha256', s).update(`${ts}.${b}`).digest('hex')}`

describe('verifyElevenLabsSignature', () => {
  const ts = Math.floor(now / 1000)

  it('accepts a fresh, correct signature', () => {
    expect(verifyElevenLabsSignature(body, sign(ts), secret, now)).toBe(true)
  })

  it('rejects a missing header or secret', () => {
    expect(verifyElevenLabsSignature(body, undefined, secret, now)).toBe(false)
    expect(verifyElevenLabsSignature(body, sign(ts), '', now)).toBe(false)
  })

  it('rejects a wrong secret or a changed body', () => {
    expect(verifyElevenLabsSignature(body, sign(ts, body, 'other'), secret, now)).toBe(false)
    expect(verifyElevenLabsSignature(body + ' ', sign(ts), secret, now)).toBe(false)
  })

  it('rejects malformed headers', () => {
    expect(verifyElevenLabsSignature(body, 'v0=abc', secret, now)).toBe(false)
    expect(verifyElevenLabsSignature(body, `t=${ts}`, secret, now)).toBe(false)
    expect(verifyElevenLabsSignature(body, `t=${ts},v0=zz`, secret, now)).toBe(false)
  })

  it('rejects signatures older than 30 minutes', () => {
    expect(verifyElevenLabsSignature(body, sign(ts - 29 * 60), secret, now)).toBe(true)
    expect(verifyElevenLabsSignature(body, sign(ts - 31 * 60), secret, now)).toBe(false)
  })
})
