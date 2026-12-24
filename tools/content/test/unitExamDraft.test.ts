import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { unitExam } from '../../../cms/schemaTypes/unitExam'

const docs = JSON.parse(readFileSync(new URL('../drafts/unit-exam-rome.json', import.meta.url), 'utf8')) as any[]
const fieldNames = (t: any): string[] => (t.fields ?? []).map((f: any) => f.name)
const field = (t: any, name: string) => t.fields.find((f: any) => f.name === name)

describe('hand-written Rome unit exam draft', () => {
  const doc = docs[0]

  it('is a single unitExam draft, never approved', () => {
    expect(docs).toHaveLength(1)
    expect(doc._id).toBe('drafts.unitExam-rome')
    expect(doc._type).toBe('unitExam')
    expect(doc.status).toBe('draft')
  })

  it('uses only schema fields', () => {
    const allowed = new Set(['_id', '_type', ...fieldNames(unitExam)])
    for (const k of Object.keys(doc)) expect(allowed.has(k), k).toBe(true)
    for (const part of ['listening', 'reading']) {
      const sub = new Set(['_type', ...fieldNames(field(unitExam, part))])
      for (const k of Object.keys(doc[part])) expect(sub.has(k), `${part}.${k}`).toBe(true)
    }
  })

  it('references the Rome story and chat scenario', () => {
    expect(doc.listening.story._ref).toBe('story-rome-1')
    expect(doc.speakingScenario._ref).toBe('chat-rome-2')
  })

  it('has 3-6 well-formed questions per part, each with a topic', () => {
    for (const part of ['listening', 'reading']) {
      const qs = doc[part].questions as any[]
      expect(qs.length).toBeGreaterThanOrEqual(3)
      expect(qs.length).toBeLessThanOrEqual(6)
      expect(new Set(qs.map((q) => q._key)).size).toBe(qs.length)
      for (const q of qs) {
        expect(q.options.length).toBeGreaterThanOrEqual(2)
        expect(q.answer).toBeGreaterThanOrEqual(0)
        expect(q.answer).toBeLessThan(q.options.length)
        expect(q.topic.trim()).not.toBe('')
      }
    }
  })
})
