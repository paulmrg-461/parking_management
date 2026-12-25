// Tests for the pass-renewal-intent Edge Function (mock gateway + PostgREST).

import { assert, assertEquals } from 'jsr:@std/assert@^1'
import type { PaymentGateway } from '../_shared/payment_gateway.ts'
import { handle, type PassRenewalIntentDeps } from './index.ts'

const TOKEN = 'a'.repeat(48)

type Recorded = { name: string; params: Record<string, unknown> }

function gateway(configured = true): PaymentGateway {
  return {
    name: 'wompi',
    isConfigured: () => configured,
    createCheckout: (input) =>
      Promise.resolve({
        checkoutUrl: `https://checkout.test/p/?reference=${input.reference}` +
          `&redirect=${encodeURIComponent(input.redirectUrl)}`,
      }),
    verifyEvent: () => Promise.resolve(null),
    findTransaction: () => Promise.resolve(null),
    findByReference: () => Promise.resolve([]),
  }
}

function deps(
  options: {
    configured?: boolean
    redirect?: string
    allowedOrigins?: string
    rpcResult?: { ok: boolean; status: number; body: unknown }
    records?: Recorded[]
  } = {},
): PassRenewalIntentDeps {
  const records = options.records ?? []
  return {
    gateway: gateway(options.configured ?? true),
    redirectBase: () => options.redirect ?? 'https://parking.test',
    allowedOrigins: () => options.allowedOrigins ?? '',
    rpc: (name, params) => {
      records.push({ name, params })
      return Promise.resolve(
        options.rpcResult ?? {
          ok: true,
          status: 200,
          body: {
            intent_id: 12,
            reference: 'PM-1A2B3C4D5E6F',
            amount: 80000,
            currency: 'COP',
            status: 'pending',
            expires_at: '2026-11-17T12:30:00.000Z',
          },
        },
      )
    },
  }
}

const post = (body: unknown) =>
  new Request('https://fn.test/pass-renewal-intent', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })

Deno.test('pass-renewal-intent valid token returns checkout_url', async () => {
  const records: Recorded[] = []
  const response = await handle(post({ token: TOKEN }), deps({ records }))
  assertEquals(response.status, 200)
  const body = await response.json()
  assertEquals(body.intent_id, 12)
  assertEquals(body.amount, 80000)
  assert(body.checkout_url.includes('/renew?t=') || body.checkout_url.includes('%2Frenew'))
  assertEquals(records.length, 1)
  assertEquals(records[0].name, 'create_pass_renewal_intent')
  assertEquals(records[0].params.p_token, TOKEN)
})

Deno.test('pass-renewal-intent malformed token -> 400', async () => {
  for (const body of [{ token: 'short' }, { token: 'z'.repeat(48) }, {}, { token: 12 }]) {
    const response = await handle(post(body), deps())
    assertEquals(response.status, 400)
    assertEquals((await response.json()).message, 'InvalidLinkError')
  }
})

Deno.test('pass-renewal-intent RPC error maps its status', async () => {
  const cases: Array<[string, number]> = [
    ['PassRenewalNotFoundError', 404],
    ['PassRenewalPaidError', 409],
    ['PassRenewalExpiredError', 409],
    ['OnlinePaymentsDisabledError', 409],
    ['AmountTooLowError', 422],
    ['PaymentThrottledError', 429],
  ]
  for (const [name, status] of cases) {
    const response = await handle(
      post({ token: TOKEN }),
      deps({ rpcResult: { ok: false, status: 400, body: { message: name } } }),
    )
    assertEquals(response.status, status, name)
    assertEquals((await response.json()).message, name)
  }
})

Deno.test('pass-renewal-intent missing keys -> 503 without a DB call', async () => {
  const records: Recorded[] = []
  const response = await handle(
    post({ token: TOKEN }),
    deps({ configured: false, records }),
  )
  assertEquals(response.status, 503)
  assertEquals((await response.json()).message, 'PaymentsNotConfiguredError')
  assertEquals(records.length, 0)
})

Deno.test('pass-renewal-intent never echoes a secret', async () => {
  const response = await handle(post({ token: TOKEN }), deps())
  const text = JSON.stringify(await response.json())
  assert(!text.includes('WOMPI'))
  assert(!text.includes('secret'))
  assert(!text.includes('prv_'))
})

const from = (origin: string, method = 'POST') =>
  new Request('https://fn.test/pass-renewal-intent', {
    method,
    headers: { 'Content-Type': 'application/json', origin },
    body: method === 'POST' ? JSON.stringify({ token: TOKEN }) : undefined,
  })
const allowOrigin = (response: Response) =>
  response.headers.get('Access-Control-Allow-Origin')

Deno.test('pass-renewal-intent echoes its own web origin on success and errors', async () => {
  const own = 'https://parking.test'
  const refused = { ok: false, status: 400, body: { message: 'PaymentThrottledError' } }
  const cases: Array<[Parameters<typeof deps>[0], number]> = [
    [{}, 200],
    [{ rpcResult: refused }, 429],
    [{ configured: false }, 503],
  ]
  for (const [options, status] of cases) {
    const response = await handle(from(own), deps(options))
    assertEquals(response.status, status)
    assertEquals(allowOrigin(response), own)
    assertEquals(response.headers.get('Vary'), 'Origin')
    await response.body?.cancel()
  }
})

Deno.test('pass-renewal-intent refuses an unknown origin before any call', async () => {
  const records: Recorded[] = []
  let checkouts = 0
  const base = deps({ records })
  const response = await handle(from('https://evil.test'), {
    ...base,
    gateway: {
      ...base.gateway,
      createCheckout: () => {
        checkouts++
        return Promise.resolve({ checkoutUrl: '' })
      },
    },
  })
  assertEquals(response.status, 403)
  assertEquals((await response.json()).message, 'OriginNotAllowedError')
  assertEquals(allowOrigin(response), null)
  assertEquals(response.headers.get('Vary'), 'Origin')
  assertEquals(records.length, 0)
  assertEquals(checkouts, 0)
})

Deno.test('pass-renewal-intent preflight only approves an allowed origin', async () => {
  const override = deps({ allowedOrigins: 'https://pay.test' })
  const ok = await handle(from('https://pay.test', 'OPTIONS'), override)
  assertEquals(ok.status, 200)
  assertEquals(allowOrigin(ok), 'https://pay.test')
  assertEquals(ok.headers.get('Access-Control-Allow-Methods'), 'POST, OPTIONS')
  const unknown = await handle(from('https://parking.test', 'OPTIONS'), override)
  assertEquals(allowOrigin(unknown), null)
  await ok.body?.cancel()
  await unknown.body?.cancel()
})

Deno.test('pass-renewal-intent without any origin configured stays inert but readable', async () => {
  const records: Recorded[] = []
  for (const redirect of ['', '  ']) {
    const inert = deps({ redirect, records })
    const preflight = await handle(from('http://localhost:5173', 'OPTIONS'), inert)
    assertEquals(allowOrigin(preflight), 'http://localhost:5173')
    await preflight.body?.cancel()
    const response = await handle(from('http://localhost:5173'), inert)
    assertEquals(response.status, 503)
    assertEquals(allowOrigin(response), 'http://localhost:5173')
    assertEquals((await response.json()).message, 'PaymentsNotConfiguredError')
  }
  assertEquals(records.length, 0)
})
