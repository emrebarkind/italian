import { Timestamp, type DocumentData } from 'firebase-admin/firestore'
import { PAID_CHAT_MINUTES_PER_DAY } from '../cost/constants.js'

export function isEntitled(doc: DocumentData | undefined, now: Date): boolean {
  return [doc?.tripPassUntil, doc?.premiumUntil].some(
    (until) => until instanceof Timestamp && until.toMillis() > now.getTime(),
  )
}

export function freeChatLimitFor(entitled: boolean, baseLimit: number): number {
  return entitled ? PAID_CHAT_MINUTES_PER_DAY : baseLimit
}
