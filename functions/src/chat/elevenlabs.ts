// ElevenLabs HTTP calls. Verified against the API reference and the official
// JS SDK 2.86.0: GET /v1/convai/conversation/token?agent_id=... with the
// `xi-api-key` header returns `{ token, conversation_id }`.

type Fetch = (url: string, init: { headers: Record<string, string> }) => Promise<{
  ok: boolean
  status: number
  json(): Promise<unknown>
}>

export async function fetchConversationToken(
  agentId: string,
  apiKey: string,
  fetchImpl: Fetch = fetch,
): Promise<{ token: string; conversationId?: string }> {
  const url = new URL('https://api.elevenlabs.io/v1/convai/conversation/token')
  url.searchParams.set('agent_id', agentId)
  const res = await fetchImpl(url.toString(), { headers: { 'xi-api-key': apiKey } })
  if (!res.ok) throw new Error(`ElevenLabs token request failed: ${res.status}`)
  const body = (await res.json()) as { token?: unknown; conversation_id?: unknown }
  if (typeof body.token !== 'string') throw new Error('ElevenLabs token missing')
  return {
    token: body.token,
    conversationId: typeof body.conversation_id === 'string' ? body.conversation_id : undefined,
  }
}
