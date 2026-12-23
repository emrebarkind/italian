import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

export const wordMatchGame = defineType({
  name: 'wordMatchGame',
  title: 'Word match game',
  type: 'document',
  fields: [
    defineField({name: 'title', type: 'string', validation: (r) => r.required()}),
    defineField({
      name: 'items',
      type: 'array',
      validation: (r) => r.required().min(3),
      of: [
        {
          type: 'object',
          name: 'wordMatchItem',
          fields: [
            {name: 'word', type: 'reference', to: [{type: 'word'}], validation: (r: any) => r.required()},
            {
              name: 'image',
              type: 'image',
              description: 'Optional. Without a picture the app shows a text-only card.',
            },
          ],
        },
      ],
    }),
    defineField({name: 'listenRound', title: 'Include listening round', type: 'boolean', initialValue: false}),
    ...commonFields(),
  ],
})

export const paintingWordGame = defineType({
  name: 'paintingWordGame',
  title: 'Painting word game',
  type: 'document',
  fields: [
    defineField({name: 'title', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'image', type: 'image', validation: (r) => r.required()}),
    defineField({name: 'artworkTitle', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'artist', type: 'string', validation: (r) => r.required()}),
    defineField({name: 'year', type: 'string', validation: (r) => r.required()}),
    defineField({
      name: 'hotspots',
      type: 'array',
      of: [
        {
          type: 'object',
          name: 'hotspot',
          fields: [
            {
              name: 'box',
              type: 'object',
              description: 'Fractions (0-1) of the image width/height.',
              fields: ['x', 'y', 'w', 'h'].map((n) => ({
                name: n,
                type: 'number',
                validation: (r: any) => r.required().min(0).max(1),
              })),
            },
            {name: 'correctWord', type: 'reference', to: [{type: 'word'}], validation: (r: any) => r.required()},
            {name: 'optionWords', type: 'array', of: [{type: 'reference', to: [{type: 'word'}]}]},
          ],
        },
      ],
    }),
    defineField({name: 'storyAfter', type: 'text', description: 'Short text shown after the game.'}),
    ...commonFields(),
  ],
})
