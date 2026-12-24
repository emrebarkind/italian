// Pre-voices every lesson pattern and variant into the functions' TTS cache
// (Firestore ttsCache/{sha1(model, voice, text)}), so the Say ladder, chunk
// review and day win play instantly. Reads published days and their drafts;
// the cache is server-only, and voicePattern still serves only approved text.
//   GOOGLE_ACCESS_TOKEN=... OPENROUTER_API_KEY=... npx tsx prewarmVoice.ts --region rome [--yes]
import './loadEnv'
import { createHash } from 'node:crypto'
import { fileURLToPath } from 'node:url'
import { arg, createStore, env, flag, isMain } from './cli'
import { OPENROUTER_TTS_MODEL, OPENROUTER_TTS_USD_PER_1K_CHARS, OPENROUTER_TTS_VOICE } from './narrate'

export function ttsCacheKey(text: string): string {
  return createHash('sha1').update(`${OPENROUTER_TTS_MODEL}\n${OPENROUTER_TTS_VOICE}\n${text}`).digest('hex')
}

/** Every pattern and variant text, deduplicated, exactly as written. */
export function patternTexts(days: { patterns?: { italian?: string; variantItalian?: string }[] }[]): string[] {
  const out: string[] = []
  for (const d of days)
    for (const p of d.patterns ?? [])
      for (const t of [p.italian, p.variantItalian]) if (typeof t === 'string' && t.trim() && !out.includes(t)) out.push(t)
  return out
}

export async function prewarm(
  texts: string[],
  o: { project: string; googleToken: string; openRouterKey: string; fetchImpl?: typeof fetch },
): Promise<{ cached: number; voiced: number; chars: number }> {
  const f = o.fetchImpl ?? fetch
  const base = `https://firestore.googleapis.com/v1/projects/${o.project}/databases/(default)/documents/ttsCache`
  const google = { Authorization: `Bearer ${o.googleToken}` }
  let cached = 0
  let voiced = 0
  let chars = 0
  for (const text of texts) {
    const url = `${base}/${ttsCacheKey(text)}`
    if ((await f(url, { method: 'GET', headers: google })).status === 200) {
      cached++
      continue
    }
    const speech = await f('https://openrouter.ai/api/v1/audio/speech', {
      method: 'POST',
      headers: { Authorization: `Bearer ${o.openRouterKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ model: OPENROUTER_TTS_MODEL, input: text, voice: OPENROUTER_TTS_VOICE, response_format: 'mp3' }),
    })
    if (!speech.ok) throw new Error(`TTS failed for "${text}": ${speech.status}`)
    const mp3 = Buffer.from(await speech.arrayBuffer()).toString('base64')
    const write = await f(url, {
      method: 'PATCH',
      headers: { ...google, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fields: {
          mp3: { stringValue: mp3 },
          text: { stringValue: text.slice(0, 500) },
          model: { stringValue: OPENROUTER_TTS_MODEL },
          voice: { stringValue: OPENROUTER_TTS_VOICE },
          createdAt: { timestampValue: new Date().toISOString() },
        },
      }),
    })
    if (!write.ok) throw new Error(`cache write failed for "${text}": ${write.status}`)
    voiced++
    chars += text.length
  }
  return { cached, voiced, chars }
}

async function main() {
  const region = arg('region')
  const store = createStore() as unknown as { client: { fetch(q: string, p: object): Promise<unknown[]> } }
  const days = (await store.client.fetch(
    `*[_type == "day" && region->slug.current == $region]{ patterns[]{ italian, variantItalian } }`,
    { region },
  )) as { patterns?: { italian?: string; variantItalian?: string }[] }[]
  const texts = patternTexts(days)
  const chars = texts.reduce((n, t) => n + t.length, 0)
  console.log(`${texts.length} pattern texts, ${chars} characters (at most ≈ $${((chars / 1000) * OPENROUTER_TTS_USD_PER_1K_CHARS).toFixed(3)}).`)
  if (!flag('yes')) return console.log('Nothing was sent. Re-run with --yes to voice what the cache lacks.')
  const r = await prewarm(texts, {
    project: process.env.FIREBASE_PROJECT ?? 'viaggio-dev-4b2fe',
    googleToken: env('GOOGLE_ACCESS_TOKEN'),
    openRouterKey: env('OPENROUTER_API_KEY'),
  })
  console.log(`already cached ${r.cached}, voiced ${r.voiced} (${r.chars} characters).`)
}

if (isMain(fileURLToPath(import.meta.url))) await main()
