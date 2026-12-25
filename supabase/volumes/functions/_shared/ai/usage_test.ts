import { assertEquals } from 'jsr:@std/assert@^1'
import { closeUsage } from './usage.ts'

type Call = { rpc: string; authorization: string; body: Record<string, unknown> }

const caller = { authorization: 'Bearer expired', lotId: '3', apikey: 'anon' }
const usage = { status: 'ok', input_tokens: 10, output_tokens: 5 }

async function record(
  serviceKey: string,
  answer: (rpc: string) => Response | Error,
): Promise<Call[]> {
  const calls: Call[] = []
  const originalFetch = globalThis.fetch
  const originalError = console.error
  Deno.env.set('SUPABASE_URL', 'https://db.test')
  Deno.env.set('SUPABASE_SERVICE_ROLE_KEY', serviceKey)
  console.error = () => {}
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const rpc = String(input).split('/rpc/')[1]
    calls.push({
      rpc,
      authorization: new Headers(init?.headers).get('Authorization') ?? '',
      body: JSON.parse(String(init?.body)),
    })
    const result = answer(rpc)
    return result instanceof Error ? Promise.reject(result) : Promise.resolve(result)
  }) as typeof fetch
  try {
    await closeUsage(caller, 'report_assistant', 7, usage)
  } finally {
    globalThis.fetch = originalFetch
    console.error = originalError
    Deno.env.delete('SUPABASE_URL')
    Deno.env.delete('SUPABASE_SERVICE_ROLE_KEY')
  }
  return calls
}

const missing = () =>
  new Response(JSON.stringify({ code: 'PGRST202', message: 'not found' }), { status: 404 })

Deno.test('closeUsage closes with the service role, not the expired token', async () => {
  const calls = await record('service', () => new Response('true', { status: 200 }))
  assertEquals(calls, [{
    rpc: 'ai_usage_close',
    authorization: 'Bearer service',
    body: { p_request_id: 7, p_lot_id: 3, p_feature: 'report_assistant', p_usage: usage },
  }])
})

Deno.test('closeUsage does not retry a reservation that was already closed', async () => {
  const calls = await record('service', () => new Response('false', { status: 200 }))
  assertEquals(calls.map((call) => call.rpc), ['ai_usage_close'])
})

Deno.test('closeUsage on a database without the RPC falls back to the caller', async () => {
  const calls = await record('service', (rpc) =>
    rpc === 'ai_usage_close' ? missing() : new Response(null, { status: 204 }))
  assertEquals(calls.map((call) => [call.rpc, call.authorization]), [
    ['ai_usage_close', 'Bearer service'],
    ['ai_usage_record', 'Bearer expired'],
  ])
  assertEquals(calls[1].body, { p_request_id: 7, p_usage: usage })
})

Deno.test('closeUsage without a service key uses the caller only', async () => {
  const calls = await record('', () => new Response(null, { status: 204 }))
  assertEquals(calls.map((call) => call.rpc), ['ai_usage_record'])
})

Deno.test('closeUsage never throws', async () => {
  const calls = await record('service', () => new Error('network down'))
  assertEquals(calls.length, 2)
})
