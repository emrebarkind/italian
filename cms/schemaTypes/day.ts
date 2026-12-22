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
    ...commonFields(),
  ],
})
