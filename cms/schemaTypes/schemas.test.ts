import {describe, expect, it} from 'vitest'
import {schemaTypes} from './index'
import {
  STORY_MARKER,
  countStoryWords,
  markupToText,
  sentenceKey,
  storySentences,
  validateStoryBody,
} from './storyBody'
import markerFixture from './storyMarkers.fixture.json'
import sentenceFixture from './storySentences.fixture.json'

const documents = schemaTypes.filter((t) => t.type === 'document')
const fieldNames = (t: any): string[] => (t.fields ?? []).map((f: any) => f.name)

describe('schemas', () => {
  it('defines every content type', () => {
    expect(documents.map((d) => d.name).sort()).toEqual(
      [
        'chatScenario',
        'concept',
        'cultureNote',
        'day',
        'paintingWordGame',
        'region',
        'story',
        'unitExam',
        'word',
        'wordMatchGame',
      ].sort(),
    )
  })

  it.each(documents.map((d) => [d.name, d] as const))(
    '%s has status, explanationLang and reviewReport',
    (_name, doc) => {
      const names = fieldNames(doc)
      expect(names).toContain('status')
      expect(names).toContain('explanationLang')
      expect(names).toContain('reviewReport')
      const fields = (doc as any).fields
      const status = fields.find((f: any) => f.name === 'status')
      expect(status.initialValue).toBe('draft')
      expect(status.options.list.map((o: any) => o.value)).toEqual([
        'draft',
        'in_review',
        'approved',
      ])
      expect(fields.find((f: any) => f.name === 'explanationLang').initialValue).toBe('en')
      expect(fields.find((f: any) => f.name === 'reviewReport').readOnly).toBe(true)
    },
  )

  it('day references words, story, game and chatScenario', () => {
    const day = documents.find((d) => d.name === 'day') as any
    for (const n of ['words', 'story', 'game', 'chatScenario']) {
      expect(fieldNames(day)).toContain(n)
    }
  })

  it('day has a grammar focus, a notice and patterns', () => {
    const day = documents.find((d) => d.name === 'day') as any
    for (const n of ['grammarFocus', 'noticeQuestion', 'noticeRule', 'patterns']) {
      expect(fieldNames(day)).toContain(n)
    }
  })

  it('a day pattern may carry an optional variant for "Make it yours"', () => {
    const day = documents.find((d) => d.name === 'day') as any
    const pattern = day.fields.find((f: any) => f.name === 'patterns').of[0]
    const field = (n: string) => pattern.fields.find((f: any) => f.name === n)
    expect(requires(field('italian'))).toBe(true)
    expect(requires(field('english'))).toBe(true)
    for (const n of ['variantItalian', 'variantEnglish']) {
      expect(field(n)?.type).toBe('string')
      expect(requires(field(n))).toBe(false)
    }
  })

  it('day has an optional Notice bridge of at most 240 characters', () => {
    const day = documents.find((d) => d.name === 'day') as any
    const bridge = day.fields.find((f: any) => f.name === 'bridge')
    expect(bridge?.type).toBe('text')
    expect(requires(bridge)).toBe(false)
    let max: number | undefined
    const rule: any = new Proxy(
      {},
      {
        get: (_t, prop) => (n?: number) => {
          if (prop === 'max') max = n
          return rule
        },
      },
    )
    bridge.validation(rule)
    expect(max).toBe(240)
  })

  it('day has an optional English goal of at most 80 characters', () => {
    const day = documents.find((d) => d.name === 'day') as any
    const goal = day.fields.find((f: any) => f.name === 'goalEn')
    expect(goal?.type).toBe('string')
    expect(goal.description).toMatch(/Course path/)
    expect(requires(goal)).toBe(false)
    let max: number | undefined
    const rule: any = new Proxy(
      {},
      {
        get: (_t, prop) => (n?: number) => {
          if (prop === 'max') max = n
          return rule
        },
      },
    )
    goal.validation(rule)
    expect(max).toBe(80)
  })

  it('region has grammar, communication and dialect notes', () => {
    const region = documents.find((d) => d.name === 'region') as any
    for (const n of ['grammarGoal', 'communicationGoal', 'dialectNote']) {
      expect(fieldNames(region)).toContain(n)
    }
  })
})

const words = (n: number) => Array.from({length: n}, (_, i) => `w${i}`).join(' ')

describe('story body validation', () => {
  it('counts markup by its surface text', () => {
    expect(countStoryWords('Order [[w_caffe|un caffè]] at the bar.')).toBe(6)
    expect(countStoryWords('')).toBe(0)
  })

  it('rejects fewer than 150 words', () => {
    expect(validateStoryBody(words(149))).toMatch(/150/)
  })

  it('rejects more than 400 words', () => {
    expect(validateStoryBody(words(401))).toMatch(/400/)
  })

  it('accepts the 150 and 400 boundaries', () => {
    expect(validateStoryBody(words(150))).toBe(true)
    expect(validateStoryBody(words(400))).toBe(true)
  })

  it('markup surface text is what counts', () => {
    const body = `[[w_a|per favore]] ${words(148)}`
    expect(countStoryWords(body)).toBe(150)
    expect(validateStoryBody(body)).toBe(true)
  })

  it('is wired into story.body', () => {
    const story = documents.find((d) => d.name === 'story') as any
    const body = story.fields.find((f: any) => f.name === 'body')
    expect(body.validation).toBeTypeOf('function')
    let custom: any
    const rule: any = {
      required: () => rule,
      custom: (fn: any) => {
        custom = fn
        return rule
      },
    }
    body.validation(rule)
    expect(custom(words(10))).toMatch(/150/)
    expect(custom(words(200))).toBe(true)
  })
})

/** Runs a field's validation against a recording rule; true when it calls required(). */
const requires = (field: any): boolean => {
  if (typeof field.validation !== 'function') return false
  let required = false
  const rule: any = new Proxy(
    {},
    {
      get: (_t, prop) => () => {
        if (prop === 'required') required = true
        return rule
      },
    },
  )
  field.validation(rule)
  return required
}

describe('game images', () => {
  const doc = (name: string) => documents.find((d) => d.name === name) as any
  const field = (fields: any[], name: string) => fields.find((f: any) => f.name === name)

  it('word-match item picture is optional (the app shows a text card)', () => {
    const items = field(doc('wordMatchGame').fields, 'items')
    const item = items.of.find((o: any) => o.name === 'wordMatchItem')
    expect(field(item.fields, 'image').type).toBe('image')
    expect(requires(field(item.fields, 'image'))).toBe(false)
    expect(requires(field(item.fields, 'word'))).toBe(true)
  })

  it('painting game still requires its image', () => {
    expect(requires(field(doc('paintingWordGame').fields, 'image'))).toBe(true)
  })
})

describe('story sentences (shared fixture with the app)', () => {
  it.each(sentenceFixture.cases)('splits $body', ({body, sentences}) => {
    expect(storySentences(body)).toEqual(sentences)
  })

  it.each(sentenceFixture.keys)('keys $text', ({text, key}) => {
    expect(sentenceKey(text)).toBe(key)
  })

  it('story has optional per-sentence translations', () => {
    const story = documents.find((d) => d.name === 'story') as any
    const sentences = story.fields.find((f: any) => f.name === 'sentences')
    expect(sentences.type).toBe('array')
    const item = sentences.of[0]
    expect(item.type).toBe('object')
    expect(item.fields.map((f: any) => f.name)).toEqual(['italian', 'english'])
    expect(sentences.validation).toBeUndefined()
  })
})

describe('story markers (shared fixture with tools/content and the app)', () => {
  it.each(markerFixture.cases)('$body', ({body, text, ids}) => {
    expect(markupToText(body)).toBe(text)
    expect([...body.matchAll(STORY_MARKER)].map((m) => m[1])).toEqual(ids)
  })

  it('concept is a knowledge-graph node: id, name, level, prerequisites, L1 errors', () => {
    const concept = documents.find((d) => d.name === 'concept') as any
    for (const n of ['conceptId', 'name', 'cefr', 'prerequisites', 'commonErrors', 'ruleEn', 'examples']) {
      expect(fieldNames(concept)).toContain(n)
    }
    const id = concept.fields.find((f: any) => f.name === 'conceptId')
    const v = (id.validation as any)
    expect(v).toBeDefined()
  })

  it('day lists the concepts it teaches', () => {
    const day = documents.find((d) => d.name === 'day') as any
    const concepts = day.fields.find((f: any) => f.name === 'concepts')
    expect(concepts.type).toBe('array')
    expect(concepts.of[0].to[0].type).toBe('concept')
  })
})

describe('unit exam', () => {
  const exam = () => documents.find((d) => d.name === 'unitExam') as any
  const field = (fields: any[], name: string) => fields.find((f: any) => f.name === name)

  it('mixes the unit: region, listening, reading, speaking and writing', () => {
    for (const n of ['region', 'listening', 'reading', 'speakingScenario', 'writingPrompt', 'status']) {
      expect(fieldNames(exam())).toContain(n)
    }
    expect(field(exam().fields, 'region').to[0].type).toBe('region')
    expect(field(exam().fields, 'speakingScenario').to[0].type).toBe('chatScenario')
  })

  it('listening plays an approved story; reading has a text; both ask questions', () => {
    const listening = field(exam().fields, 'listening')
    expect(fieldNames(listening)).toEqual(expect.arrayContaining(['story', 'questions']))
    expect(field(listening.fields, 'story').to[0].type).toBe('story')
    const reading = field(exam().fields, 'reading')
    expect(fieldNames(reading)).toEqual(expect.arrayContaining(['text', 'questions']))
  })

  it('a question has a prompt, options, the right answer and a topic', () => {
    const q = field(field(exam().fields, 'reading').fields, 'questions').of[0]
    expect(fieldNames(q)).toEqual(expect.arrayContaining(['prompt', 'options', 'answer', 'topic']))
  })

  it('every required part is required', () => {
    for (const n of ['region', 'listening', 'reading', 'speakingScenario', 'writingPrompt']) {
      expect(requires(field(exam().fields, n)), n).toBe(true)
    }
  })
})
