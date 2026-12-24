import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

export const region = defineType({
  name: 'region',
  title: 'Region',
  type: 'document',
  fields: [
    defineField({name: 'name', type: 'string', validation: (r) => r.required()}),
    defineField({
      name: 'slug',
      type: 'slug',
      options: {source: 'name'},
      validation: (r) => r.required(),
    }),
    defineField({name: 'order', type: 'number', validation: (r) => r.required().integer()}),
    defineField({
      name: 'cefr',
      title: 'CEFR level',
      type: 'string',
      options: {list: ['A0', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2']},
      validation: (r) => r.required(),
    }),
    defineField({name: 'isOpen', title: 'Open to learners', type: 'boolean', initialValue: false}),
    defineField({name: 'grammarGoal', title: 'Grammar goal', type: 'string'}),
    defineField({name: 'communicationGoal', title: 'Communication goal', type: 'string'}),
    defineField({name: 'dialectNote', title: 'Dialect note', type: 'text', rows: 2}),
    ...commonFields(),
  ],
})
