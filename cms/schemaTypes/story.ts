import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'
import {validateStoryBody} from './storyBody'

export const story = defineType({
  name: 'story',
  title: 'Story',
  type: 'document',
  fields: [
    defineField({name: 'title', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'category', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'cover', type: 'image'}),
    defineField({
      name: 'body',
      type: 'text',
      rows: 16,
      description:
        'English story, 150-400 words. Mark Italian words as [[wordId|surface text]], e.g. Order [[w_caffe|un caffè]] at the bar.',
      validation: (rule) => rule.required().custom((value) => validateStoryBody(value as string | undefined)),
    }),
    defineField({name: 'translationEn', title: 'English translation', type: 'text'}),
    defineField({
      name: 'sentences',
      title: 'Sentence translations',
      type: 'array',
      description:
        'One entry per sentence of the body, in order: the sentence exactly as read (markers stripped) and its natural English. The app shows it under "Translate" on that sentence.',
      of: [
        {
          type: 'object',
          name: 'storySentence',
          fields: [
            defineField({name: 'italian', title: 'Sentence', type: 'text', rows: 2}),
            defineField({name: 'english', title: 'English', type: 'text', rows: 2}),
          ],
          preview: {select: {title: 'italian', subtitle: 'english'}},
        },
      ],
    }),
    defineField({name: 'audio', type: 'file', options: {accept: 'audio/*'}}),
    defineField({
      name: 'alignment',
      title: 'Audio alignment',
      type: 'array',
      description: 'ElevenLabs character timestamps, written by the audio script.',
      readOnly: true,
      of: [
        {
          type: 'object',
          name: 'alignmentPoint',
          fields: [
            {name: 'charStart', type: 'number'},
            {name: 'startSec', type: 'number'},
          ],
        },
      ],
    }),
    ...commonFields(),
  ],
})
