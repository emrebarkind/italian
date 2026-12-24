import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

export const day = defineType({
  name: 'day',
  title: 'Day',
  type: 'document',
  fields: [
    defineField({name: 'region', type: 'reference', to: [{type: 'region'}], validation: (r) => r.required()}),
    defineField({name: 'number', type: 'number', validation: (r) => r.required().integer().min(1)}),
    defineField({name: 'theme', type: 'string', validation: (r) => r.required()}),
    defineField({
      name: 'goalEn',
      title: 'Goal (English)',
      description: 'The English can-do sentence shown on the Course path, e.g. "Ask for something politely".',
      type: 'string',
      validation: (r) => r.max(80),
    }),
    defineField({
      name: 'words',
      type: 'array',
      of: [{type: 'reference', to: [{type: 'word'}]}],
    }),
    defineField({name: 'story', type: 'reference', to: [{type: 'story'}]}),
    defineField({
      name: 'game',
      type: 'reference',
      to: [{type: 'wordMatchGame'}, {type: 'paintingWordGame'}],
    }),
    defineField({name: 'chatScenario', type: 'reference', to: [{type: 'chatScenario'}]}),
    defineField({
      name: 'concepts',
      title: 'Concepts',
      description: 'The grammar and pattern concepts this day teaches.',
      type: 'array',
      of: [{type: 'reference', to: [{type: 'concept'}]}],
    }),
    defineField({
      name: 'grammarFocus',
      title: 'Grammar focus',
      description: "The day's one grammar point, e.g. \"c'è / ci sono\".",
      type: 'string',
    }),
    defineField({
      name: 'noticeQuestion',
      title: 'Notice: question',
      description: 'Asked after the story, pointing at examples of the grammar focus.',
      type: 'text',
      rows: 2,
    }),
    defineField({
      name: 'noticeRule',
      title: 'Notice: rule',
      description: 'The rule in at most three short sentences.',
      type: 'text',
      rows: 3,
    }),
    defineField({
      name: 'bridge',
      title: 'Notice: bridge',
      description:
        "Optional. One or two sentences Gatto says at the top of Notice, linking today's grammar to something the learner already knows in English.",
      type: 'text',
      rows: 2,
      validation: (r) => r.max(240),
    }),
    defineField({
      name: 'patterns',
      title: 'Patterns',
      description: 'Useful sentences the day teaches.',
      type: 'array',
      of: [
        {
          type: 'object',
          name: 'pattern',
          fields: [
            defineField({name: 'italian', type: 'string', validation: (r) => r.required()}),
            defineField({name: 'english', type: 'string', validation: (r) => r.required()}),
            defineField({
              name: 'variantItalian',
              title: 'Variant (Italian)',
              description:
                'Optional. The same pattern with one part changed, e.g. "Vorrei un cornetto." for "Vorrei un caffè." The Say step asks for it in "Make it yours". Fill both variant fields or neither.',
              type: 'string',
            }),
            defineField({
              name: 'variantEnglish',
              title: 'Variant (English)',
              description: 'The English of the variant, e.g. "I would like a croissant."',
              type: 'string',
            }),
          ],
        },
      ],
    }),
    ...commonFields(),
  ],
})
