import { DAILY_CALL_SECONDS, ENTITLED_CALL_SECONDS, FREE_CALL_SECONDS } from '../cost/constants.js'

export function maxCallSecondsFor(mode: 'daily' | 'free', entitled: boolean): number {
  if (entitled) return ENTITLED_CALL_SECONDS
  return mode === 'free' ? FREE_CALL_SECONDS : DAILY_CALL_SECONDS
}
