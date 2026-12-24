// Tests for the payment-webhook Edge Function (mock gateway + mock PostgREST).

import { assertEquals } from 'jsr:@std/assert@^1'
import type { GatewayEvent, PaymentGateway } from './payment_gateway.ts'
import { handle, type PaymentWebhookDeps } from '../payment-webhook/index.ts'
import { WompiGateway } from './wompi_gateway.ts'

type Recorded = { name: string; params: Record<string, unknown> }

const approved: GatewayEvent = {
  transactionId: 'tx-1',
  reference: 'PM-1A2B3C4D5E6F',
  status: 'APPROVED',
  amount: 6000,
  currency: 'COP',
  method: 'CARD',
  occurredAt: '2026-11-17T12:00:00.000Z',
  raw: { id: 'tx-1' },
}

function gateway(
  event: GatewayEvent | null,
  signatureOk = true,
  lookup: { trusted?: boolean; found?: GatewayEvent | null | Error; asked?: string[] } = {},
): PaymentGateway {
  return {
    name: 'wompi',
    isConfigured: () => true,
    createCheckout: () => Promise.reject(new Error('not used')),
    verifyEvent: () =>
      Promise.resolve(
        signatureOk && event ? { ...event, trusted: lookup.trusted ?? true } : null,
      ),
    findTransaction: (id) => {
      lookup.asked?.push(id)
      const found = lookup.found ?? null
      return found instanceof Error ? Promise.reject(found) : Promise.resolve(found)
    },
    findByReference: () => Promise.resolve([]),
  }
}

function deps(
  options: {
    event?: GatewayEvent | null
    configured?: boolean
    rpcResult?: { ok: boolean; status: number; body: unknown }
    records?: Recorded[]
  } = {},
): PaymentWebhookDeps {
  const records = options.records ?? []
  return {
    gateway: gateway(options.event ?? approved),
    configured: () => options.configured ?? true,
    rpc: (name, params) => {
      records.push({ name, params })
      return Promise.resolve(
        options.rpcResult ?? {
          ok: true,
          status: 200,
          body: { applied: true, duplicate: false, outcome: 'applied' },
        },
      )
    },
  }
}

const post = (body: unknown) =>
  new Request('https://fn.test/payment-webhook', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  })

const transactionEvent = {
  event: 'transaction.updated',
  data: { transaction: { id: 'tx-1', status: 'APPROVED' } },
  signature: { properties: [], checksum: 'x' },
  timestamp: 1763000000,
}

Deno.test('payment-webhook valid event calls apply_payment_event once', async () => {
  const records: Recorded[] = []
  const response = await handle(post(transactionEvent), deps({ records }))
  assertEquals(response.status, 200)
  const body = await response.json()
  assertEquals(body.applied, true)
  assertEquals(body.outcome, 'applied')
  assertEquals(records.length, 1)
  assertEquals(records[0].name, 'apply_payment_event')
  assertEquals(records[0].params.p_gateway, 'wompi')
  const payload = records[0].params.p_event as Record<string, unknown>
  assertEquals(payload.transaction_id, 'tx-1')
  assertEquals(payload.amount, 6000)
  assertEquals(payload.status, 'APPROVED')
})

Deno.test('payment-webhook duplicate returns 200 applied=false', async () => {
  const response = await handle(
    post(transactionEvent),
    deps({
      rpcResult: {
        ok: true,
        status: 200,
        body: { applied: false, duplicate: true, outcome: 'ignored' },
      },
    }),
  )
  assertEquals(response.status, 200)
  const body = await response.json()
  assertEquals(body.applied, false)
  assertEquals(body.outcome, 'ignored')
})

Deno.test('payment-webhook bad checksum -> 401 and no RPC call', async () => {
  const records: Recorded[] = []
  const response = await handle(
    post(transactionEvent),
    { ...deps({ records }), gateway: gateway(approved, false) },
  )
  assertEquals(response.status, 401)
  const body = await response.json()
  assertEquals(body.message, 'InvalidSignatureError')
  assertEquals(records.length, 0)
})

Deno.test('payment-webhook no events secret -> 503 configured=false', async () => {
  const records: Recorded[] = []
  const response = await handle(
    post(transactionEvent),
    deps({ configured: false, records }),
  )
  assertEquals(response.status, 503)
  const body = await response.json()
  assertEquals(body.configured, false)
  assertEquals(records.length, 0)
})

Deno.test('payment-webhook PENDING and non-transaction events -> 200 ignored', async () => {
  const records: Recorded[] = []
  const pending = await handle(
    post(transactionEvent),
    deps({
      event: { ...approved, status: 'PENDING' },
      records,
    }),
  )
  assertEquals(pending.status, 200)
  assertEquals((await pending.json()).ignored, true)

  const other = await handle(
    post({ event: 'transaction.created' }),
    deps({ records }),
  )
  assertEquals(other.status, 200)
  assertEquals((await other.json()).ignored, true)
  assertEquals(records.length, 0)
})

Deno.test('payment-webhook RPC failure -> 500', async () => {
  const response = await handle(
    post(transactionEvent),
    deps({
      rpcResult: { ok: false, status: 500, body: { message: 'UnknownDatabaseError' } },
    }),
  )
  assertEquals(response.status, 500)
})

async function hint(
  found: GatewayEvent | null | Error,
  options: { event?: GatewayEvent; signatureOk?: boolean; trusted?: boolean } = {},
) {
  const records: Recorded[] = []
  const asked: string[] = []
  const logs: string[] = []
  const originalLog = console.log
  console.log = (line: string) => logs.push(line)
  try {
    const response = await handle(post(transactionEvent), {
      ...deps({ records }),
      gateway: gateway(options.event ?? approved, options.signatureOk ?? true, {
        trusted: options.trusted ?? false,
        found,
        asked,
      }),
    })
    return { status: response.status, body: await response.json(), records, asked, logs }
  } finally {
    console.log = originalLog
  }
}

Deno.test('payment-webhook trusted event never calls Wompi', async () => {
  const result = await hint(new Error('no call expected'), { trusted: true })
  assertEquals(result.status, 200)
  assertEquals(result.asked, [])
  assertEquals(result.records.length, 1)
})

Deno.test('payment-webhook hint applies what Wompi answers, not the event', async () => {
  const found: GatewayEvent = {
    ...approved,
    status: 'VOIDED',
    occurredAt: '2026-11-17T11:00:00.000Z',
    raw: { from: 'wompi' },
  }
  const result = await hint(found)
  assertEquals(result.status, 200)
  assertEquals(result.asked, ['tx-1'])
  assertEquals(result.records.length, 1)
  const payload = result.records[0].params.p_event as Record<string, unknown>
  assertEquals(payload.status, 'VOIDED')
  assertEquals(payload.occurred_at, '2026-11-17T11:00:00.000Z')
  assertEquals(payload.raw, { from: 'wompi' })
})

Deno.test('payment-webhook hint for another payment applies nothing', async () => {
  const others: Array<GatewayEvent | null> = [
    null,
    { ...approved, transactionId: 'tx-2' },
    { ...approved, reference: 'PM-OTHER' },
    { ...approved, amount: 5000 },
    { ...approved, currency: 'USD' },
  ]
  for (const found of others) {
    const result = await hint(found)
    assertEquals(result.status, 200)
    assertEquals(result.body, { applied: false, outcome: 'not_confirmed' })
    assertEquals(result.records, [])
    // Logged, without the reference or the transaction.
    assertEquals(result.logs.length, 1)
    assertEquals(result.logs[0].includes('not_confirmed'), true)
    assertEquals(/PM-|tx-/.test(result.logs[0]), false)
  }
})

Deno.test('payment-webhook hint without an answer -> 500 so Wompi retries', async () => {
  const result = await hint(new Error('PaymentLookupError'))
  assertEquals(result.status, 500)
  assertEquals(result.records, [])
})

Deno.test('payment-webhook hint that is still pending is ignored', async () => {
  const result = await hint({ ...approved, status: 'PENDING' })
  assertEquals(result.status, 200)
  assertEquals(result.records, [])
})

Deno.test('payment-webhook bad signature never calls Wompi', async () => {
  const result = await hint(approved, { signatureOk: false })
  assertEquals(result.status, 401)
  assertEquals(result.asked, [])
})

// The whole path with the real adapter: one captured event, re-split into a new
// transaction id and pointed at another intent of the same amount.
Deno.test('payment-webhook re-split attack pays nothing in either window', async () => {
  const secret = 'test-events-secret'
  const originalFetch = globalThis.fetch
  Deno.env.set('WOMPI_EVENTS_SECRET', secret)
  Deno.env.set('WOMPI_PRIVATE_KEY', 'prv_test_123')
  // Wompi knows only the genuine transaction.
  globalThis.fetch = ((input: string | URL | Request) =>
    Promise.resolve(
      String(input).endsWith('/transactions/1234-49201')
        ? new Response(JSON.stringify({
          data: {
            id: '1234-49201',
            reference: 'PM-MINE',
            status: 'APPROVED',
            amount_in_cents: 600000,
            currency: 'COP',
          },
        }))
        : new Response('{}', { status: 404 }),
    )) as typeof fetch
  try {
    for (const age of [60, 3 * 3600]) {
      const timestamp = Math.floor(Date.now() / 1000) - age
      const digest = await crypto.subtle.digest(
        'SHA-256',
        new TextEncoder().encode(`1234-49201APPROVED600000${timestamp}${secret}`),
      )
      const checksum = [...new Uint8Array(digest)]
        .map((byte) => byte.toString(16).padStart(2, '0')).join('')
      const send = async (properties: string[], change: Record<string, unknown>) => {
        const records: Recorded[] = []
        const response = await handle(
          post({
            event: 'transaction.updated',
            data: {
              transaction: {
                id: '1234-49201',
                status: 'APPROVED',
                amount_in_cents: 600000,
                currency: 'COP',
                reference: 'PM-MINE',
                ...change,
              },
            },
            signature: { properties, checksum },
            timestamp,
          }),
          { ...deps({ records }), gateway: new WompiGateway() },
        )
        return { status: response.status, applied: records.length }
      }
      const list = ['transaction.id', 'transaction.status', 'transaction.amount_in_cents']
      assertEquals(
        await send(['transaction.x', ...list], {
          x: '1234-',
          id: '49201',
          reference: 'PM-OTHER',
        }),
        { status: 200, applied: 0 },
      )
      // Same transaction, other reference, with a list that forces the lookup.
      assertEquals(
        await send(['transaction.x', ...list], { x: '', reference: 'PM-OTHER' }),
        { status: 200, applied: 0 },
      )
      assertEquals(await send(list, {}), { status: 200, applied: 1 })
    }
  } finally {
    globalThis.fetch = originalFetch
    Deno.env.delete('WOMPI_EVENTS_SECRET')
    Deno.env.delete('WOMPI_PRIVATE_KEY')
  }
})
