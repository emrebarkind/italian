import { describe, expect, it } from 'vitest'
import { parseCli } from './report'

describe('parseCli', () => {
  it('parses the documented flags', () => {
    expect(parseCli(['--from', '2027-01-01', '--to', '2027-01-07', '--emulator'])).toEqual({
      from: '2027-01-01',
      to: '2027-01-07',
      project: undefined,
      emulator: true,
    })
  })
  it('rejects missing or malformed dates', () => {
    expect(() => parseCli(['--from', '2027-01-01'])).toThrow()
    expect(() => parseCli(['--from', 'x', '--to', '2027-01-07'])).toThrow()
    expect(() => parseCli(['--from', '2027-02-01', '--to', '2027-01-07'])).toThrow()
  })
})
