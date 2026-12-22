export const MIN_STORY_WORDS = 150
export const MAX_STORY_WORDS = 400

const MARKER = /\[\[[^[\]|]+\|([^[\]|]+)\]\]/g

/** Reduces `[[wordId|surface]]` markup to its surface text. */
export function markupToText(body: string): string {
  return body.replace(MARKER, '$1')
}

export function countStoryWords(body: string): number {
  const text = markupToText(body).trim()
  return text === '' ? 0 : text.split(/\s+/).length
}

/** Sanity custom validator: true when valid, otherwise an error message. */
export function validateStoryBody(body?: string): true | string {
  if (body === undefined || body === null) return true // `required()` reports this
  const n = countStoryWords(body)
  if (n < MIN_STORY_WORDS) {
    return `Story must be at least ${MIN_STORY_WORDS} words (currently ${n}).`
  }
  if (n > MAX_STORY_WORDS) {
    return `Story must be at most ${MAX_STORY_WORDS} words (currently ${n}).`
  }
  return true
}
