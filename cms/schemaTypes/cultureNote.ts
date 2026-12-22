import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

export const cultureNote = defineType({
  name: 'cultureNote',
  title: 'Culture note',
  type: 'document',
  fields: [
    defineField({name: 'title', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'body', type: 'text', validation: (r) => r.required()}),
    defineField({name: 'image', type: 'image'}),
    ...commonFields(),
  ],
})
