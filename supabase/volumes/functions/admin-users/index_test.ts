// CORS of every early answer of admin-users (no network: the caller is refused
// before any call).

import { assertEquals } from 'jsr:@std/assert@^1'
import { handle } from './index.ts'

const WEB = 'https://app.example.com'

const request = (origin: string, method = 'POST') =>
  new Request('https://fn.test/admin-users', { method, headers: { origin } })

async function withAllowed(value: string, run: () => Promise<void>) {
  const previous = Deno.env.get('ALLOWED_ORIGINS')
  Deno.env.set('ALLOWED_ORIGINS', value)
  try {
    await run()
  } finally {
    if (previous === undefined) Deno.env.delete('ALLOWED_ORIGINS')
    else Deno.env.set('ALLOWED_ORIGINS', previous)
  }
}

Deno.test('admin-users: preflight and 401 carry the staff origin', () =>
  withAllowed(WEB, async () => {
    for (const [method, status] of [['OPTIONS', 200], ['POST', 401]] as const) {
      const own = await handle(request(WEB, method))
      assertEquals(own.status, status)
      assertEquals(own.headers.get('Access-Control-Allow-Origin'), WEB)
      await own.body?.cancel()
      const other = await handle(request('https://evil.test', method))
      assertEquals(other.headers.get('Access-Control-Allow-Origin'), null)
      await other.body?.cancel()
    }
  }))

Deno.test('admin-users: without ALLOWED_ORIGINS any origin reads the 401', () =>
  withAllowed('', async () => {
    const response = await handle(request('https://any.test'))
    assertEquals(response.status, 401)
    assertEquals(response.headers.get('Access-Control-Allow-Origin'), '*')
    assertEquals((await response.json()).message, 'AuthenticationError')
  }))
