const LEVELS = ['A0', 'A1', 'A2', 'B1', 'B2', 'C1', 'C2']

/**
 * A CEFR level in the server's spelling ('A0'…'C2'). The app stores `a0`,
 * and the beginner rules compare with `A0`. Anything unknown is 'A0'.
 */
export function normalizeCefr(value: unknown): string {
  const level = typeof value === 'string' ? value.trim().toUpperCase() : ''
  return LEVELS.includes(level) ? level : 'A0'
}
