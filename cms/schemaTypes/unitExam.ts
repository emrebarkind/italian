import {defineField, defineType} from 'sanity'
import {commonFields} from './commonFields'

/** A multiple-choice question; `topic` names what a wrong answer says to review. */
const examQuestion = {
  type: 'object',
  name: 'examQuestion',
  fields: [
    defineField({name: 'prompt', title: 'Question (English)', type: 'string', validation: (r) => r.required()}),
    defineField({
      name: 'options',
      type: 'array',
      of: [{type: 'string'}],
      validation: (r) => r.required().min(2).max(4),
    }),
    defineField({
      name: 'answer',
      title: 'Right option (0 = first)',
      type: 'number',
      validation: (r) => r.required().integer().min(0).max(3),
    }),
    defineField({
      name: 'topic',
      title: 'Topic',
      description: 'What to review when this is wrong, e.g. "essere: sono / è" or "ordering at the bar".',
      type: 'string',
      validation: (r) => r.required(),
    }),
  ],
}

const questions = defineField({
  name: 'questions',
  type: 'array',
  of: [examQuestion],
  validation: (r) => r.required().min(3).max(6),
})

/**
 * End-of-unit exam (spec §4): no new topic, a mix of everything in the unit.
 * Listening on one of the unit's stories, reading on a short text, a talk
 * with Gatto on one of the unit's chat scenarios and a short writing.
 */
export const unitExam = defineType({
  name: 'unitExam',
  title: 'Unit exam',
  type: 'document',
  fields: [
    defineField({
      name: 'region',
      title: 'Unit (region)',
      type: 'reference',
      to: [{type: 'region'}],
      validation: (r) => r.required(),
    }),
    defineField({
      name: 'listening',
      type: 'object',
      validation: (r) => r.required(),
      fields: [
        defineField({
          name: 'story',
          title: 'Story to listen to',
          description: 'A narrated story of this unit.',
          type: 'reference',
          to: [{type: 'story'}],
          validation: (r) => r.required(),
        }),
        questions,
      ],
    }),
    defineField({
      name: 'reading',
      type: 'object',
      validation: (r) => r.required(),
      fields: [
        defineField({
          name: 'text',
          title: 'Italian text',
          type: 'text',
          rows: 6,
          validation: (r) => r.required(),
        }),
        questions,
      ],
    }),
    defineField({
      name: 'speakingScenario',
      title: 'Speaking scenario',
      description: 'A chat scenario of this unit; the learner says its target phrases.',
      type: 'reference',
      to: [{type: 'chatScenario'}],
      validation: (r) => r.required(),
    }),
    defineField({
      name: 'writingPrompt',
      title: 'Writing prompt (English)',
      type: 'string',
      validation: (r) => r.required(),
    }),
    ...commonFields(),
  ],
})
