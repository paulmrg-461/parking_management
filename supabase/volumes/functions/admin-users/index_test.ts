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

// ---------------------------------------------------------------------------
// The last admin of a lot (0202): the database decides, before GoTrue changes.
// ---------------------------------------------------------------------------
type Call = { method: string; path: string; body: Record<string, unknown> }
const BEFORE = {
  role: 'admin',
  is_active: true,
  display_name: 'Ana',
  members: [{ user_id: 2, lot_id: 1, role: 'admin' }],
}

/** A platform admin sends [payload]; returns the answer and every write. */
async function send(
  payload: Record<string, unknown>,
  options: { rule?: string; goTrue?: number } = {},
) {
  const calls: Call[] = []
  const answer = (body: unknown, status = 200) =>
    Promise.resolve(new Response(JSON.stringify(body), { status }))
  const fake = (input: unknown, init?: { method?: string; body?: unknown }) => {
    const path = String(input).replace(/^.*\/(rest|auth)\/v1\//, '$1:')
    const method = init?.method ?? 'GET'
    if (path === 'auth:user') return answer({ id: 'auth-boss' })
    if (path.startsWith('rest:audit_log')) return answer(null)
    if (method !== 'GET') {
      calls.push({ method, path, body: init?.body ? JSON.parse(String(init.body)) : {} })
    }
    if (path === 'rest:rpc/admin_update_user') {
      return options.rule ? answer({ message: options.rule }, 400) : answer(BEFORE)
    }
    if (path.startsWith('auth:admin/users/')) {
      return method === 'GET' ? answer({}) : answer({ msg: 'no' }, options.goTrue ?? 200)
    }
    if (path.startsWith('rest:users?auth_user_id=eq.auth-boss')) {
      return answer([{ id: 1, is_active: true, is_platform_admin: true }])
    }
    if (path.startsWith('rest:users?')) {
      return answer([{
        id: 2,
        auth_user_id: 'auth-ana',
        username: 'ana',
        role: 'admin',
        is_active: true,
        is_platform_admin: false,
      }])
    }
    if (path.startsWith('rest:lot_members?')) return answer([{ lot_id: 1 }])
    return Promise.reject(new Error(`unexpected ${method} ${path}`))
  }
  const real = globalThis.fetch
  globalThis.fetch = fake as typeof fetch
  try {
    const response = await handle(
      new Request('https://fn.test/admin-users', {
        method: 'POST',
        headers: { authorization: 'Bearer token' },
        body: JSON.stringify(payload),
      }),
    )
    return { status: response.status, body: await response.json(), calls }
  } finally {
    globalThis.fetch = real
  }
}

const paths = (calls: Call[]) => calls.map((call) => `${call.method} ${call.path}`)

for (
  const [name, payload] of [
    ['deactivate', { action: 'update', id: 2, is_active: false }],
    ['change the role', { action: 'update', id: 2, role: 'operator' }],
    ['delete', { action: 'delete', id: 2 }],
  ] as const
) {
  Deno.test(`admin-users: ${name}: the last admin of a lot is refused untouched`, async () => {
    const run = await send(payload, { rule: 'LastAdminError' })
    assertEquals([run.status, run.body.message], [409, 'LastAdminError'])
    assertEquals(paths(run.calls), ['POST rest:rpc/admin_update_user'])
  })
}

Deno.test('admin-users: the change is stored before GoTrue is asked', async () => {
  const update = await send({ action: 'update', id: 2, role: 'operator', is_active: false })
  assertEquals(update.status, 200)
  assertEquals(paths(update.calls), [
    'POST rest:rpc/admin_update_user',
    'PUT auth:admin/users/auth-ana',
  ])
  assertEquals(update.calls[0].body, {
    p_user_id: 2,
    p_role: 'operator',
    p_is_active: false,
    p_display_name: null,
    p_lot_id: null,
  })
  const removal = await send({ action: 'delete', id: 2 })
  assertEquals(paths(removal.calls), [
    'POST rest:rpc/admin_update_user',
    'DELETE auth:admin/users/auth-ana',
    'DELETE rest:users?id=eq.2',
  ])
  assertEquals(removal.calls[0].body.p_is_active, false)
})

Deno.test('admin-users: a refusal of GoTrue puts the user back', async () => {
  const run = await send({ action: 'update', id: 2, role: 'operator', lot_id: 9 }, { goTrue: 422 })
  assertEquals([run.status, run.body.message], [400, 'no'])
  assertEquals(paths(run.calls).slice(2), [
    'PATCH rest:users?id=eq.2',
    'POST rest:lot_members?on_conflict=user_id,lot_id',
    'DELETE rest:lot_members?user_id=eq.2&lot_id=eq.9',
  ])
  assertEquals(run.calls[2].body, { role: 'admin', is_active: true, display_name: 'Ana' })
})

Deno.test('admin-users: without a clear answer nobody gets the access back', async () => {
  const run = await send({ action: 'delete', id: 2 }, { goTrue: 504 })
  assertEquals(run.status, 400)
  assertEquals(paths(run.calls), [
    'POST rest:rpc/admin_update_user',
    'DELETE auth:admin/users/auth-ana',
  ])
})

Deno.test('admin-users: a new PIN or a lot alone asks only what it needs', async () => {
  const pin = await send({ action: 'update', id: 2, pin: '123456' })
  // The caller of this test administers lot 1, like the target.
  assertEquals(paths(pin.calls), ['PUT auth:admin/users/auth-ana'])
  const lot = await send({ action: 'update', id: 2, lot_id: 3 })
  assertEquals(paths(lot.calls), ['POST rest:rpc/admin_update_user'])
  const bad = await send({ action: 'update', id: 2, is_active: 'no' })
  assertEquals([bad.status, bad.calls.length], [400, 0])
})
