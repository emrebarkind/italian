export const MIN_STORY_WORDS = 150
export const MAX_STORY_WORDS = 400

/**
 * A story vocabulary marker, `[[wordId|surface text]]`: group 1 is the word
 * id, group 2 the surface text. Single source of truth for TypeScript
 * (tools/content imports it); the app keeps a Dart copy in
 * app/lib/domain/content/story_markup.dart. All three are checked against
 * storyMarkers.fixture.json. Global flag: use with `replace`/`matchAll` only
 * (never `test`/`exec`, which keep `lastIndex` state).
 */
export const STORY_MARKER = /\[\[([^[\]|]+)\|([^[\]|]+)\]\]/g

/** Reduces `[[wordId|surface]]` markup to its surface text. */
export function markupToText(body: string): string {
  return body.replace(STORY_MARKER, '$2')
}

/**
 * The sentences of a story as read: markers resolved to their surface text,
 * each trimmed. Same split as the app's `sentenceStarts`
 * (app/lib/domain/content/story_reading.dart): a sentence ends at `.`, `!`
 * or `?`, and the next starts at the first non-space character after it.
 * Both are checked against storySentences.fixture.json.
 */
export function storySentences(body: string): string[] {
  const text = markupToText(body)
  const starts: number[] = []
  let atStart = true
  for (let i = 0; i < text.length; i++) {
    const ch = text[i]
    if (atStart && ch.trim() !== '') {
      starts.push(i)
      atStart = false
    }
    if (ch === '.' || ch === '!' || ch === '?') atStart = true
  }
  return starts.map((s, i) => text.slice(s, i + 1 < starts.length ? starts[i + 1] : text.length).trim())
}

/** Words as the app counts them: letters and digits, inner apostrophes kept. */
const SENTENCE_WORD = /[\p{L}\p{N}]+(?:['’][\p{L}\p{N}]+)*/gu

/** Accent folds, kept identical to `_accentFold` in story_reading.dart. */
const ACCENT_FOLD: Record<string, string> = {
  à: 'a', á: 'a', â: 'a', ã: 'a', ä: 'a', å: 'a',
  è: 'e', é: 'e', ê: 'e', ë: 'e',
  ì: 'i', í: 'i', î: 'i', ï: 'i',
  ò: 'o', ó: 'o', ô: 'o', õ: 'o', ö: 'o',
  ù: 'u', ú: 'u', û: 'u', ü: 'u',
  ç: 'c', ñ: 'n', ý: 'y', ÿ: 'y',
  '’': "'",
}

/**
 * What a story sentence and its `sentences[].italian` entry are compared
 * by: lower case, accents and curly apostrophes folded, punctuation dropped,
 * words joined by one space. Empty for a sentence with no words.
 */
export function sentenceKey(text: string): string {
  const folded = [...text.toLowerCase()].map((c) => ACCENT_FOLD[c] ?? c).join('')
  return (folded.match(SENTENCE_WORD) ?? []).join(' ')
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
