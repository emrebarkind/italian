import {defineField} from 'sanity'

/** Fields shared by every content document: review workflow + language. */
export const commonFields = () => [
  defineField({
    name: 'status',
    title: 'Status',
    type: 'string',
    description: 'Only "approved" documents are ever shown in the app.',
    options: {
      list: [
        {title: 'Draft', value: 'draft'},
        {title: 'In review', value: 'in_review'},
        {title: 'Approved', value: 'approved'},
      ],
      layout: 'radio',
    },
    initialValue: 'draft',
    validation: (rule) => rule.required(),
  }),
  defineField({
    name: 'explanationLang',
    title: 'Explanation language',
    type: 'string',
    initialValue: 'en',
  }),
  defineField({
    name: 'reviewReport',
    title: 'Review report',
    type: 'text',
    description: 'Audit report produced by the content script.',
    readOnly: true,
  }),
]
