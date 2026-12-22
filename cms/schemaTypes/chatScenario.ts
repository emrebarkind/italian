import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

export const chatScenario = defineType({
  name: 'chatScenario',
  title: 'Chat scenario',
  type: 'document',
  fields: [
    defineField({
      name: 'giuliaRole',
      title: "Giulia's role",
      type: 'string',
      validation: (r) => r.required(),
    }),
    defineField({name: 'userTask', title: "Learner's task", type: 'text', validation: (r) => r.required()}),
    defineField({
      name: 'targetWords',
      type: 'array',
      of: [{type: 'reference', to: [{type: 'word'}]}],
    }),
    defineField({name: 'targetPhrases', type: 'array', of: [{type: 'string'}]}),
    defineField({
      name: 'cultureNotes',
      type: 'array',
      of: [{type: 'reference', to: [{type: 'cultureNote'}]}],
    }),
    ...commonFields(),
  ],
})
