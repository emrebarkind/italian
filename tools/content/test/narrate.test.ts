import { describe, expect, it, vi } from 'vitest'
import { CostMeter } from '../cost'
import {
  alignmentPoints,
  ElevenLabsTts,
  narrateDay,
  OPENROUTER_TTS_MODEL,
  OPENROUTER_TTS_VOICE,
  OpenRouterTts,
  wordSpeech,
  wordTimesToAlignment,
  writeNarrationDraft,
  type Tts,
} from '../narrate'
import { FakeStore } from './helpers'

const BODY = 'Order [[w_caffe|un caffè]] now. Then go.'
const SURFACE = 'Order un caffè now. Then go.'
const ref = (id: string) => ({ _type: 'reference', _ref: id })

function seed(store: FakeStore) {
  store.docs.set('day-rome-2', {
    _id: 'day-rome-2',
    _type: 'day',
    status: 'in_review',
    story: ref('story-rome-2'),
    words: [ref('word-rome-2-caffe'), ref('word-rome-2-acqua'), ref('word-rome-2-conto'), ref('word-other-x')],
  })
  store.docs.set('story-rome-2', { _id: 'story-rome-2', _type: 'story', status: 'approved', title: 'T', body: BODY, _rev: 'r1' })
  store.docs.set('word-rome-2-caffe', { _id: 'word-rome-2-caffe', _type: 'word', status: 'approved', italian: 'caffè', article: 'il', _rev: 'r2' })
  store.docs.set('word-rome-2-acqua', { _id: 'word-rome-2-acqua', _type: 'word', status: 'approved', italian: 'acqua', article: "l'", _rev: 'r3' })
  store.docs.set('word-rome-2-conto', { _id: 'word-rome-2-conto', _type: 'word', status: 'in_review', italian: 'conto', article: 'il', _rev: 'r4' })
  // Not referenced by the day: never narrated even though it matches the id prefix.
  store.docs.set('word-rome-2-extra', { _id: 'word-rome-2-extra', _type: 'word', status: 'approved', italian: 'extra', _rev: 'r5' })
}

function fakeTts() {
  const texts: string[] = []
  let built = 0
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
  return {
    factory: () => {
      built++
      return tts
    },
    texts,
    built: () => built,
  }
}

const run = (store: FakeStore, tts: () => Tts, yes: boolean, lines: string[] = [], force = false) =>
  narrateDay(
    { store, tts, meter: new CostMeter(), out: { log: (s: string) => lines.push(s), warn: (s: string) => lines.push(s) } },
    { region: 'rome', dayNumber: 2, yes, force, usdPer1kChars: 0.08 },
  )

describe('narrateDay', () => {
  it('without --yes prints the estimate, builds no TTS client and calls no API', async () => {
    const store = new FakeStore()
    seed(store)
    const t = fakeTts()
    const lines: string[] = []
    await run(store, t.factory, false, lines)
    expect(t.built()).toBe(0)
    expect(t.texts).toHaveLength(0)
    expect(store.uploads).toHaveLength(0)
    expect(store.patches).toHaveLength(0)
    expect(store.created).toHaveLength(0)
    const chars = SURFACE.length + 'il caffè'.length + "l'acqua".length
    const out = lines.join('\n')
    expect(out).toContain(`${chars} characters`)
    expect(out).toMatch(/--yes/)
  })

  it("narrates only the published day's approved story and words", async () => {
    const store = new FakeStore()
    seed(store)
    const t = fakeTts()
    const lines: string[] = []
    await run(store, t.factory, true, lines)
    expect(t.texts).toEqual([SURFACE, 'il caffè', "l'acqua"])
    const out = lines.join('\n')
    expect(out).toMatch(/word-rome-2-conto.*not approved/)
    expect(out).toMatch(/word-other-x.*not published/)
    expect(out).not.toMatch(/word-rome-2-extra/)
  })

  it('fails clearly when the day is not published', async () => {
    const store = new FakeStore()
    seed(store)
    store.docs.delete('day-rome-2')
    await expect(run(store, fakeTts().factory, true)).rejects.toThrow(/day-rome-2 is not published/)
  })

  it('never patches published documents: audio goes on a draft copy for the editor to hear', async () => {
    const store = new FakeStore()
    seed(store)
    await run(store, fakeTts().factory, true)
    expect(store.patches).toHaveLength(0)
    expect(store.docs.get('story-rome-2')!.audio).toBeUndefined()

    const draft = store.docs.get('drafts.story-rome-2')!
    expect(draft).toMatchObject({ _type: 'story', status: 'approved', title: 'T', body: BODY })
    expect(draft._rev).toBeUndefined()
    expect(draft.audio).toEqual({ _type: 'file', asset: { _type: 'reference', _ref: 'file-1-mp3' } })
    const points = draft.alignment as any[]
    expect(points.map((a) => a.charStart)).toEqual([0, 6, 9, 15, 20, 25])
    expect(points[1]).toMatchObject({ _type: 'alignmentPoint', charStart: 6, startSec: 0.6 })
    expect(points.every((a) => typeof a._key === 'string')).toBe(true)

    const word = store.docs.get('drafts.word-rome-2-caffe')!
    expect(word).toMatchObject({ status: 'approved', italian: 'caffè' })
    expect(word.audio).toBeTruthy()
    expect(word.alignment).toBeUndefined()
    expect(store.created.map((d) => d._id).sort()).toEqual([
      'drafts.story-rome-2',
      'drafts.word-rome-2-acqua',
      'drafts.word-rome-2-caffe',
    ])
  })

  it('patches an existing draft at its revision when its text matches', async () => {
    const store = new FakeStore()
    seed(store)
    store.docs.set('drafts.word-rome-2-caffe', {
      ...store.docs.get('word-rome-2-caffe'),
      _id: 'drafts.word-rome-2-caffe',
      exampleEn: 'edited',
      _rev: 'd1',
    })
    await run(store, fakeTts().factory, true)
    expect(store.patches).toEqual([
      expect.objectContaining({ id: 'drafts.word-rome-2-caffe', ifRevisionId: 'd1', set: { audio: expect.anything() } }),
    ])
    expect(store.docs.get('drafts.word-rome-2-caffe')!.exampleEn).toBe('edited')
  })

  it('skips a document whose draft has different text', async () => {
    const store = new FakeStore()
    seed(store)
    store.docs.set('drafts.story-rome-2', { ...store.docs.get('story-rome-2'), _id: 'drafts.story-rome-2', body: 'New text.' })
    const t = fakeTts()
    const lines: string[] = []
    await run(store, t.factory, true, lines)
    expect(t.texts).not.toContain(SURFACE)
    expect(lines.join('\n')).toMatch(/story-rome-2: its draft has unpublished text edits/)
  })

  it('does not attach audio if the published document changed meanwhile', async () => {
    const store = new FakeStore()
    seed(store)
    const t = fakeTts()
    const realUpload = store.uploadAudio.bind(store)
    store.uploadAudio = async (b, f) => {
      store.docs.get('story-rome-2')!._rev = 'r1-changed'
      return realUpload(b, f)
    }
    const lines: string[] = []
    await run(store, t.factory, true, lines)
    expect(store.docs.has('drafts.story-rome-2')).toBe(false)
    expect(lines.join('\n')).toMatch(/story-rome-2 changed while narrating/)
  })

  it('skips already narrated documents unless --force', async () => {
    const store = new FakeStore()
    seed(store)
    store.docs.get('word-rome-2-caffe')!.audio = { asset: { _ref: 'old' } }
    const t = fakeTts()
    await run(store, t.factory, true)
    expect(t.texts).not.toContain('il caffè')
    expect(t.texts).toContain("l'acqua")
    // Narrated drafts await the editor; a second run skips them too.
    const again = fakeTts()
    await run(store, again.factory, true)
    expect(again.texts).toEqual([])
    const forced = fakeTts()
    await run(store, forced.factory, true, [], true)
    expect(forced.texts).toContain('il caffè')
  })
})

describe('writeNarrationDraft', () => {
  it('refuses to write any field other than audio/alignment', async () => {
    const store = new FakeStore()
    seed(store)
    const published = store.docs.get('story-rome-2')!
    await expect(
      writeNarrationDraft(store, { id: 'story-rome-2', published, text: 'x' }, { status: 'approved' }),
    ).rejects.toThrow(/only write audio\/alignment/)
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

describe('wordTimesToAlignment', () => {
  it('gives every character of a word the start of the matching spoken word', () => {
    const a = wordTimesToAlignment('Ciao! Io sono.', [
      { word: ' Ciao!', start: 0 },
      { word: ' Io', start: 0.7 },
      { word: ' sono.', start: 1.1 },
    ])
    expect(a.characters.join('')).toBe('Ciao! Io sono.')
    expect(alignmentPoints('Ciao! Io sono.', a)).toEqual([
      { charStart: 0, startSec: 0 },
      { charStart: 6, startSec: 0.7 },
      { charStart: 9, startSec: 1.1 },
    ])
  })

  it('carries the previous time over words the recogniser missed', () => {
    const a = wordTimesToAlignment('Uno due tre', [
      { word: 'uno', start: 0.2 },
      { word: 'tre', start: 1 },
    ])
    expect(alignmentPoints('Uno due tre', a).map((p) => p.startSec)).toEqual([0.2, 0.2, 1])
  })
})

describe('OpenRouterTts', () => {
  it('voices the text with Luca, then times its words with Whisper', async () => {
    const fetchImpl = vi
      .fn()
      .mockResolvedValueOnce({ ok: true, status: 200, arrayBuffer: async () => new TextEncoder().encode('mp3').buffer, text: async () => '' })
      .mockResolvedValueOnce({
        ok: true,
        status: 200,
        json: async () => ({ words: [{ word: 'Ciao', start: 0.1 }] }),
        text: async () => '',
      })
    const r = await new OpenRouterTts('key', fetchImpl as any).withTimestamps('Ciao')
    const [ttsUrl, ttsInit] = fetchImpl.mock.calls[0] as any
    expect(ttsUrl).toBe('https://openrouter.ai/api/v1/audio/speech')
    expect(ttsInit.headers.Authorization).toBe('Bearer key')
    expect(JSON.parse(ttsInit.body)).toEqual({
      model: OPENROUTER_TTS_MODEL,
      voice: OPENROUTER_TTS_VOICE,
      input: 'Ciao',
      response_format: 'mp3',
    })
    const [sttUrl, sttInit] = fetchImpl.mock.calls[1] as any
    expect(sttUrl).toBe('https://openrouter.ai/api/v1/audio/transcriptions')
    expect(JSON.parse(sttInit.body)).toMatchObject({
      input_audio: { data: Buffer.from('mp3').toString('base64'), format: 'mp3' },
      response_format: 'verbose_json',
      timestamp_granularities: ['word'],
      language: 'it',
    })
    expect(r.audio.toString()).toBe('mp3')
    expect(alignmentPoints('Ciao', r.alignment)).toEqual([{ charStart: 0, startSec: 0.1 }])
  })

  it('fails clearly on an API error', async () => {
    const fetchImpl = vi.fn(async () => ({ ok: false, status: 402, text: async () => 'no credit' }))
    await expect(new OpenRouterTts('key', fetchImpl as any).withTimestamps('Ciao')).rejects.toThrow(/402/)
  })
})
