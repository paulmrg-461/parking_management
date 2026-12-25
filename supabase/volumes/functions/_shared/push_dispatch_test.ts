// The queue of push-dispatch against a fake PostgREST and FCM (no network).

import { assertEquals } from 'jsr:@std/assert@^1'

const pair = await crypto.subtle.generateKey(
  {
    name: 'RSASSA-PKCS1-v1_5',
    modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]),
    hash: 'SHA-256',
  },
  true,
  ['sign', 'verify'],
)
const pkcs8 = new Uint8Array(await crypto.subtle.exportKey('pkcs8', pair.privateKey))
const pem = btoa(Array.from(pkcs8, (byte) => String.fromCharCode(byte)).join(''))

const env: Record<string, string> = {
  SUPABASE_URL: 'http://db.test',
  SUPABASE_SERVICE_ROLE_KEY: 'test-service-key',
  FCM_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: 'p',
    client_email: 'a@b.test',
    private_key: `-----BEGIN PRIVATE KEY-----\n${pem}\n-----END PRIVATE KEY-----`,
    token_uri: 'http://google.test/token',
  }),
  VAPID_PUBLIC_KEY: '',
  VAPID_PRIVATE_KEY: '',
}
// The function reads its settings once, when it is loaded.
const before = Object.keys(env).map((key) => [key, Deno.env.get(key)] as const)
for (const [key, value] of Object.entries(env)) Deno.env.set(key, value)
const { handle } = await import('../push-dispatch/index.ts')
for (const [key, value] of before) {
  if (value === undefined) Deno.env.delete(key)
  else Deno.env.set(key, value)
}

type Options = { attempts?: number; tokens?: string[]; fcmStatus?: number; queueStatus?: number }

/** Runs the function once; returns its answer and every write it made. */
async function dispatch(options: Options = {}) {
  const writes: { path: string; method: string; body: unknown }[] = []
  let batch: unknown = null
  const answer = (body: unknown, status = 200) =>
    Promise.resolve(new Response(JSON.stringify(body), { status }))
  const real = globalThis.fetch
  const fake = (input: unknown, init?: { method?: string; body?: unknown }) => {
    const url = String(input)
    const method = init?.method ?? 'GET'
    if (url === 'http://google.test/token') return answer({ access_token: 't', expires_in: 3600 })
    if (url.startsWith('https://fcm.googleapis.com/')) return answer({}, options.fcmStatus ?? 200)
    if (url.endsWith('/rest/v1/rpc/take_push_batch')) {
      batch = JSON.parse(String(init?.body))
      return answer(
        [{ id: 7, user_id: 3, title: 't', body: 'b', data: {}, push_attempts: options.attempts ?? 0 }],
        options.queueStatus ?? 200,
      )
    }
    if (method === 'GET' && url.includes('/device_tokens?')) {
      return answer((options.tokens ?? ['tok']).map((token, id) => ({ id, token })))
    }
    if (method !== 'GET') {
      writes.push({
        path: url.replace('http://db.test/rest/v1/', ''),
        method,
        body: init?.body ? JSON.parse(String(init.body)) : null,
      })
      return answer(null)
    }
    return Promise.reject(new Error(`unexpected ${method} ${url}`))
  }
  globalThis.fetch = fake as typeof fetch
  try {
    const response = await handle(
      new Request('http://fn.test/push-dispatch', {
        method: 'POST',
        headers: { Authorization: 'Bearer test-service-key' },
      }),
    )
    return { status: response.status, body: await response.json(), writes, batch }
  } finally {
    globalThis.fetch = real
  }
}

Deno.test('Success: takes the queue of the configured channels and closes what it sent', async () => {
  const run = await dispatch()
  assertEquals(run.batch, { p_fcm: true, p_web: false, p_limit: 50 })
  assertEquals([run.body.sent, run.body.failed], [1, 0])
  assertEquals(run.writes.map((w) => [w.path, w.method]), [['notifications?id=eq.7', 'PATCH']])
  assertEquals(Object.keys(run.writes[0].body as object), ['pushed_at'])
})

Deno.test('Failure: the third failed attempt is not written as sent', async () => {
  const run = await dispatch({ attempts: 2, fcmStatus: 500 })
  assertEquals(run.writes.map((w) => w.body), [{ push_attempts: 3 }])
})

Deno.test('Failure: a device removed in the meantime is not a failed attempt', async () => {
  const run = await dispatch({ tokens: [] })
  assertEquals([run.body.sent, run.body.failed], [0, 0])
  assertEquals(run.writes, [])
})

Deno.test('Failure: a queue that cannot be read is an error, not an empty queue', async () => {
  const run = await dispatch({ queueStatus: 404 })
  assertEquals(run.status, 500)
  assertEquals(run.writes, [])
})

Deno.test('Security: only the service key runs it', async () => {
  const response = await handle(new Request('http://fn.test/push-dispatch', { method: 'POST' }))
  assertEquals(response.status, 403)
  await response.body?.cancel()
})
