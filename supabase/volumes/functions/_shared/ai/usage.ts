// Closes the reservation this function opened with the service role. The
// caller's token can expire while the model answers, and an open reservation
// counts its worst case against the lot for the whole day.
//
// Deploy order does not matter: on a database without `ai_usage_close` (0183),
// or without a service key, it falls back to `ai_usage_record` with the
// caller's token, as before. It never throws: usage must not break an answer.
import { serviceRpc } from '../http.ts'
import type { CallerContext } from './caller.ts'
import { rpcPost } from './postgrest.ts'

const TIMEOUT_MS = 8_000

async function closeWithServiceRole(
  lotId: string,
  feature: string,
  requestId: number,
  usage: Record<string, unknown>,
): Promise<boolean> {
  const url = Deno.env.get('SUPABASE_URL') ?? ''
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  const lot = Number(lotId)
  if (url === '' || key === '' || !Number.isInteger(lot)) return false
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    const result = await Promise.race([
      serviceRpc(url, key, 'ai_usage_close', {
        p_request_id: requestId,
        p_lot_id: lot,
        p_feature: feature,
        p_usage: usage,
      }),
      new Promise<null>((resolve) => {
        timer = setTimeout(() => resolve(null), TIMEOUT_MS)
      }),
    ])
    // `false` also ends here: the reservation was already closed.
    return result?.ok === true
  } catch (_) {
    return false
  } finally {
    clearTimeout(timer)
  }
}

export async function closeUsage(
  caller: CallerContext,
  feature: string,
  requestId: number,
  usage: Record<string, unknown>,
): Promise<void> {
  if (await closeWithServiceRole(caller.lotId, feature, requestId, usage)) return
  try {
    const result = await rpcPost(caller, 'ai_usage_record', {
      p_request_id: requestId,
      p_usage: usage,
    })
    if (result.ok) return
  } catch (_) {
    // logged below
  }
  console.error(JSON.stringify({
    fn: 'ai-usage',
    feature,
    request_id: requestId,
    error: 'ReservationNotClosed',
  }))
}
