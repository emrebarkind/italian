import { getRemoteConfig } from 'firebase-admin/remote-config'
import { DEFAULT_FREE_CHAT_MINUTES_PER_DAY } from '../cost/constants.js'

/** A usable limit from a raw Remote Config value; default otherwise. */
export function resolveFreeChatLimit(raw: unknown): number {
  const n = typeof raw === 'number' ? raw : Number(raw)
  return Number.isFinite(n) && n >= 0 ? n : DEFAULT_FREE_CHAT_MINUTES_PER_DAY
}

/**
 * `free_chat_minutes_per_day` from the Remote Config server template;
 * default 5 when the template or parameter is missing or unreadable.
 */
export async function freeChatMinutesPerDay(): Promise<number> {
  try {
    const template = await getRemoteConfig().getServerTemplate({
      defaultConfig: { free_chat_minutes_per_day: DEFAULT_FREE_CHAT_MINUTES_PER_DAY },
    })
    return resolveFreeChatLimit(template.evaluate().getNumber('free_chat_minutes_per_day'))
  } catch {
    return DEFAULT_FREE_CHAT_MINUTES_PER_DAY
  }
}
