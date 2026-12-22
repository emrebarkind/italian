import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

export const word = defineType({
  name: 'word',
  title: 'Word',
  type: 'document',
  fields: [
    defineField({
      name: 'wordId',
      type: 'string',
      description: 'Stable id used in story markup, e.g. w_caffe.',
      validation: (r) => r.required().regex(/^w_[a-z0-9_]+$/),
    }),
    defineField({name: 'italian', type: 'string', validation: (r) => r.required()}),
    defineField({
      name: 'article',
      type: 'string',
      options: {list: ['il', 'lo', 'la', "l'", 'i', 'gli', 'le', 'un', 'uno', 'una', "un'"]},
    }),
    defineField({name: 'english', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'partOfSpeech', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'ipa', title: 'IPA', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'exampleIt', title: 'Example (Italian)', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'exampleEn', title: 'Example (English)', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'audio', type: 'file', options: {accept: 'audio/*'}}),
    defineField({name: 'image', type: 'image'}),
    ...commonFields(),
  ],
})
