import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

/**
 * A grammar or pattern concept: one node of the knowledge graph
 * (docs/architecture/gatto-ai-tutor.md). Its approved rule card is the
 * reference the app pins and the evaluator's explanations must not contradict.
 */
export const concept = defineType({
  name: 'concept',
  title: 'Concept',
  type: 'document',
  fields: [
    defineField({
      name: 'conceptId',
      title: 'Concept id',
      description: 'Stable id, e.g. it.essere.presente or it.passato_prossimo.essere_aux.',
      type: 'string',
      validation: (r) =>
        r.required().regex(/^it(\.[a-z0-9_]+)+$/, {name: 'concept id (it.topic.detail)'}),
    }),
    defineField({name: 'name', title: 'Name', type: 'string', validation: (r) => r.required()}),
    defineField({
      name: 'cefr',
      title: 'CEFR level',
      type: 'string',
      options: {list: ['A0', 'A1', 'A2', 'B1', 'B2']},
      validation: (r) => r.required(),
    }),
    defineField({
      name: 'ruleEn',
      title: 'Rule (pinned reference)',
      description: 'The rule in at most three short English sentences.',
      type: 'text',
      rows: 3,
      validation: (r) => r.required(),
    }),
    defineField({
      name: 'examples',
      title: 'Examples',
      type: 'array',
      of: [{type: 'string'}],
      validation: (r) => r.min(2),
    }),
    defineField({
      name: 'prerequisites',
      title: 'Prerequisites',
      type: 'array',
      of: [{type: 'reference', to: [{type: 'concept'}]}],
    }),
    defineField({
      name: 'commonErrors',
      title: 'Common learner errors',
      description: 'Typical mistakes of English speakers, with a snake_case tag the evaluator uses.',
      type: 'array',
      of: [
        {
          type: 'object',
          name: 'commonError',
          fields: [
            defineField({name: 'tag', type: 'string', validation: (r) => r.required().regex(/^[a-z0-9_]+$/)}),
            defineField({name: 'example', type: 'string', validation: (r) => r.required()}),
            defineField({name: 'better', type: 'string'}),
          ],
        },
      ],
    }),
    ...commonFields(),
  ],
})
