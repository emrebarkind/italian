import { describe, expect, it, vi } from 'vitest'
import { CostMeter } from '../cost'
import { alignmentPoints, ElevenLabsTts, narrateDay, wordSpeech, type Tts } from '../narrate'
import { FakeStore } from './helpers'

const BODY = 'Order [[w_caffe|un caffè]] now. Then go.'
const SURFACE = 'Order un caffè now. Then go.'

function seed(store: FakeStore) {
  store.docs.set('story-rome-2', { _id: 'story-rome-2', _type: 'story', status: 'approved', body: BODY, _rev: 'r1' })
  store.docs.set('drafts.story-rome-2', { _id: 'drafts.story-rome-2', _type: 'story', status: 'approved', body: 'x' })
  store.docs.set('word-rome-2-caffe', { _id: 'word-rome-2-caffe', _type: 'word', status: 'approved', italian: 'caffè', article: 'il', _rev: 'r2' })
  store.docs.set('word-rome-2-acqua', { _id: 'word-rome-2-acqua', _type: 'word', status: 'approved', italian: 'acqua', article: "l'" })
  store.docs.set('word-rome-2-conto', { _id: 'word-rome-2-conto', _type: 'word', status: 'in_review', italian: 'conto', article: 'il' })
}

function fakeTts() {
  const texts: string[] = []
  const tts: Tts = {
    async withTimestamps(text) {
      texts.push(text)
      const chars = [...text]
      return {
        audio: Buffer.from('mp3'),
        alignment: { characters: chars, character_start_times_seconds: chars.map((_, i) => i * 0.1) },
      }
    },
  }
  return { tts, texts }
}

const run = (store: FakeStore, tts: Tts, yes: boolean, lines: string[] = [], force = false) =>
  narrateDay(
    { store, tts, meter: new CostMeter(), out: { log: (s: string) => lines.push(s), warn: (s: string) => lines.push(s) } },
    { region: 'rome', dayNumber: 2, yes, force, usdPer1kChars: 0.08 },
  )

describe('narrateDay', () => {
  it('without --yes prints the estimate and calls no API', async () => {
    const store = new FakeStore()
    seed(store)
    const { tts, texts } = fakeTts()
    const lines: string[] = []
    await run(store, tts, false, lines)
    expect(texts).toHaveLength(0)
    expect(store.uploads).toHaveLength(0)
    expect(store.patches).toHaveLength(0)
    const chars = SURFACE.length + 'il caffè'.length + "l'acqua".length
    const out = lines.join('\n')
    expect(out).toContain(`${chars} characters`)
    expect(out).toMatch(/--yes/)
  })

  it('skips unapproved documents and never narrates drafts', async () => {
    const store = new FakeStore()
    seed(store)
    const { tts, texts } = fakeTts()
    const lines: string[] = []
    await run(store, tts, true, lines)
    expect(texts).toEqual([SURFACE, "l'acqua", 'il caffè'])
    expect(store.patches.map((p) => p.id).sort()).toEqual(['story-rome-2', 'word-rome-2-acqua', 'word-rome-2-caffe'])
    expect(lines.join('\n')).toMatch(/word-rome-2-conto.*not approved/)
    expect(lines.join('\n')).toMatch(/drafts\.story-rome-2 has unpublished edits/)
  })

  it('writes the audio asset and alignment on the published story', async () => {
    const store = new FakeStore()
    seed(store)
    const { tts } = fakeTts()
    await run(store, tts, true)
    const p = store.patches.find((x) => x.id === 'story-rome-2')!
    expect(p.ifRevisionId).toBe('r1')
    expect(p.set.audio).toEqual({ _type: 'file', asset: { _type: 'reference', _ref: 'file-1-mp3' } })
    const points = p.set.alignment as any[]
    expect(points.map((a) => a.charStart)).toEqual([0, 6, 9, 15, 20, 25])
    expect(points[1]).toMatchObject({ _type: 'alignmentPoint', charStart: 6, startSec: 0.6 })
    expect(points.every((a) => typeof a._key === 'string')).toBe(true)
    const w = store.patches.find((x) => x.id === 'word-rome-2-caffe')!
    expect(w.set.alignment).toBeUndefined()
  })

  it('skips already narrated documents unless --force', async () => {
    const store = new FakeStore()
    seed(store)
    store.docs.get('word-rome-2-caffe')!.audio = { asset: { _ref: 'old' } }
    const { tts, texts } = fakeTts()
    await run(store, tts, true)
    expect(texts).not.toContain('il caffè')
    const again = fakeTts()
    await run(store, again.tts, true, [], true)
    expect(again.texts).toContain('il caffè')
  })
})

describe('alignmentPoints', () => {
  it('keeps one point per word start', () => {
    const chars = [...'Ciao Roma']
    const pts = alignmentPoints('Ciao Roma', {
      characters: chars,
      character_start_times_seconds: chars.map((_, i) => i / 10),
    })
    expect(pts).toEqual([
      { charStart: 0, startSec: 0 },
      { charStart: 5, startSec: 0.5 },
    ])
  })

  it('tolerates characters the TTS dropped', () => {
    const chars = [...'Ciao Roma'.replace(' ', '')]
    const pts = alignmentPoints('Ciao Roma', { characters: chars, character_start_times_seconds: chars.map((_, i) => i) })
    expect(pts.map((p) => p.charStart)).toEqual([0, 5])
  })
})

describe('wordSpeech', () => {
  it('joins elided articles without a space', () => {
    expect(wordSpeech("l'", 'acqua')).toBe("l'acqua")
    expect(wordSpeech('il', 'caffè')).toBe('il caffè')
    expect(wordSpeech(undefined, 'vorrei')).toBe('vorrei')
  })
})

describe('ElevenLabsTts', () => {
  it('calls the with-timestamps endpoint', async () => {
    const fetchImpl = vi.fn(async () => ({
      ok: true,
      status: 200,
      json: async () => ({
        audio_base64: Buffer.from('mp3').toString('base64'),
        alignment: { characters: ['a'], character_start_times_seconds: [0], character_end_times_seconds: [0.1] },
      }),
      text: async () => '',
    }))
    const tts = new ElevenLabsTts('key', 'voice123', fetchImpl as any)
    const r = await tts.withTimestamps('a')
    const [url, init] = fetchImpl.mock.calls[0] as unknown as [string, any]
    expect(url).toBe('https://api.elevenlabs.io/v1/text-to-speech/voice123/with-timestamps?output_format=mp3_44100_128')
    expect(init.method).toBe('POST')
    expect(init.headers['xi-api-key']).toBe('key')
    expect(JSON.parse(init.body)).toMatchObject({ text: 'a', model_id: 'eleven_multilingual_v2' })
    expect(r.audio.toString()).toBe('mp3')
    expect(r.alignment.characters).toEqual(['a'])
  })
})
