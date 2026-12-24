// Pronunciation service client (Phase 3, L2): OpenPronounce (AGPL-3.0,
// unmodified upstream image) on a private Cloud Run service. Called with the
// functions' service-account ID token. Owner decision: scores are stored but
// not shown to learners until validated on our own rated recordings
// (OpenPronounce is not measured on learners of Italian).

type Fetch = (url: string, init?: RequestInit) => Promise<Response>

export interface PronunciationResult {
  score: number
  scores: { total: number; accuracy: number; fluency: number; prosodic: number } | null
  /** False: do not show the score as it is (OpenPronounce's own verdict). */
  reliable: boolean
  mispronounced: { word: string; expected: string; heard: string; confidence: number }[]
}

const num = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v)

export function parsePronunciation(raw: unknown): PronunciationResult | null {
  const o = raw as Record<string, any> | null
  if (!o || !num(o.score)) return null
  const s = o.scores
  const scores =
    s && num(s.total) && num(s.accuracy) && num(s.fluency) && num(s.prosodic)
      ? { total: s.total, accuracy: s.accuracy, fluency: s.fluency, prosodic: s.prosodic }
      : null
  const errs: unknown[] = Array.isArray(o.differences?.errors) ? o.differences.errors : []
  return {
    score: o.score,
    scores,
    reliable: o.reliable === true,
    mispronounced: errs
      .flatMap((e: any) =>
        typeof e?.word === 'string'
          ? [{ word: e.word, expected: String(e.expected ?? ''), heard: String(e.actual ?? ''), confidence: num(e.confidence) ? e.confidence : 0 }]
          : [],
      )
      .slice(0, 10),
  }
}

/** ID token for the Cloud Run service, from the functions' metadata server. */
async function idToken(audience: string, fetchImpl: Fetch, signal?: AbortSignal): Promise<string> {
  const res = await fetchImpl(
    `http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity?audience=${encodeURIComponent(audience)}`,
    { headers: { 'Metadata-Flavor': 'Google' }, signal },
  )
  if (!res.ok) throw new Error(`metadata token ${res.status}`)
  return res.text()
}

/**
 * Scores the learner's turn against its own verbatim transcript. Never
 * throws: null when the service is off, cold, slow or failing.
 */
export async function assessPronunciation(
  input: { url: string; audioBase64: string; format: string; text: string; lang?: string; timeoutMs?: number },
  fetchImpl: Fetch = fetch,
): Promise<PronunciationResult | null> {
  const ctrl = new AbortController()
  const timer = setTimeout(() => ctrl.abort(), input.timeoutMs ?? 12_000)
  try {
    const token = await idToken(input.url, fetchImpl, ctrl.signal)
    const form = new FormData()
    form.set('file', new Blob([Buffer.from(input.audioBase64, 'base64')]), `turn.${input.format}`)
    form.set('expected_text', input.text)
    form.set('lang', input.lang ?? 'it')
    const res = await fetchImpl(`${input.url}/pronunciation`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: form,
      signal: ctrl.signal,
    })
    if (!res.ok) return null
    return parsePronunciation(await res.json())
  } catch {
    return null
  } finally {
    clearTimeout(timer)
  }
}

/** Starts a cold instance before the first turn; never throws. */
export async function warmUp(url: string, fetchImpl: Fetch = fetch): Promise<void> {
  try {
    const token = await idToken(url, fetchImpl)
    await fetchImpl(`${url}/health`, { headers: { Authorization: `Bearer ${token}` } })
  } catch {
    // Best effort.
  }
}
