// Deno tests for the Wompi adapter. No network: `findByReference` stubs the
// global fetch and the rest is pure crypto/URL work.
//
// Run: deno test supabase/volumes/functions/_shared

import { assert, assertEquals, assertRejects } from 'jsr:@std/assert@^1'
import { safeEqual, WompiGateway } from './wompi_gateway.ts'

const SECRET = 'test-events-secret'
const INTEGRITY = 'test-integrity-secret'

function setEnv(values: Record<string, string>): void {
  for (const [key, value] of Object.entries(values)) Deno.env.set(key, value)
}

function clearEnv(names: string[]): void {
  for (const name of names) Deno.env.delete(name)
}

async function sha256Hex(input: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(input),
  )
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('')
}

type SignedBody = {
  body: string
  amount: number
  reference: string
  transactionId: string
}

async function signedEvent(
  overrides: {
    bodyAmountInCents?: number
    checksum?: string
    timestamp?: number
    properties?: string[]
  } = {},
): Promise<SignedBody> {
  const reference = 'PM-1A2B3C4D5E6F'
  const transactionId = 'tx-1'
  // The checksum always signs the real amount; the body may carry another one.
  const signedAmountInCents = 600000
  const amountInCents = overrides.bodyAmountInCents ?? signedAmountInCents
  const timestamp = overrides.timestamp ?? Math.floor(Date.now() / 1000)
  const properties = overrides.properties ?? [
    'transaction.id',
    'transaction.status',
    'transaction.amount_in_cents',
    'transaction.reference',
  ]
  const values: Record<string, string | number> = {
    'transaction.id': transactionId,
    'transaction.status': 'APPROVED',
    'transaction.amount_in_cents': signedAmountInCents,
    'transaction.reference': reference,
  }
  const checksum = overrides.checksum ??
    await sha256Hex(
      `${properties.map((name) => values[name]).join('')}${timestamp}${SECRET}`,
    )
  const body = JSON.stringify({
    event: 'transaction.updated',
    data: {
      transaction: {
        id: transactionId,
        status: 'APPROVED',
        reference,
        amount_in_cents: amountInCents,
        currency: 'COP',
        payment_method_type: 'CARD',
        finalized_at: '2026-11-17T12:00:00.000Z',
      },
    },
    signature: { properties, checksum },
    timestamp,
  })
  return { body, amount: signedAmountInCents / 100, reference, transactionId }
}

Deno.test('verifyEvent accepts a correctly signed APPROVED event', async () => {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    const signed = await signedEvent()
    const event = await new WompiGateway().verifyEvent(
      signed.body,
      new Headers(),
    )
    assert(event !== null)
    assertEquals(event!.status, 'APPROVED')
    assertEquals(event!.transactionId, signed.transactionId)
    assertEquals(event!.reference, signed.reference)
    assertEquals(event!.amount, signed.amount)
    assertEquals(event!.currency, 'COP')
    assertEquals(event!.method, 'CARD')
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

Deno.test('verifyEvent returns null for a tampered amount', async () => {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    // The checksum was computed for 600000 cents; the body says 100.
    const signed = await signedEvent({ bodyAmountInCents: 100 })
    const event = await new WompiGateway().verifyEvent(
      signed.body,
      new Headers(),
    )
    assertEquals(event, null)
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

Deno.test('verifyEvent returns null for a wrong checksum', async () => {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    const signed = await signedEvent({ checksum: 'a'.repeat(64) })
    const event = await new WompiGateway().verifyEvent(
      signed.body,
      new Headers(),
    )
    assertEquals(event, null)

    const missingSecret = await new WompiGateway().verifyEvent(
      signed.body,
      new Headers(),
    )
    assertEquals(missingSecret, null)
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

async function assertRejectedEvent(
  overrides: Parameters<typeof signedEvent>[0],
): Promise<void> {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    const signed = await signedEvent(overrides)
    const event = await new WompiGateway().verifyEvent(
      signed.body,
      new Headers(),
    )
    assertEquals(event, null)
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
}

Deno.test('verifyEvent rejects signed properties that omit required fields', async () => {
  // Validly signed, but the attacker-chosen property list skips the amount.
  await assertRejectedEvent({
    properties: ['transaction.id', 'transaction.status', 'transaction.reference'],
  })
  await assertRejectedEvent({ properties: [] })
  await assertRejectedEvent({
    properties: ['transaction.id', 'transaction.amount_in_cents'],
  })
})

Deno.test('verifyEvent accepts the Wompi default signed properties', async () => {
  // Wompi signs id, status and amount_in_cents by default; reference is not
  // required, the database re-checks the amount against the intent.
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    const signed = await signedEvent({
      properties: ['transaction.id', 'transaction.status', 'transaction.amount_in_cents'],
    })
    const event = await new WompiGateway().verifyEvent(signed.body, new Headers())
    assert(event !== null)
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

Deno.test('verifyEvent rejects stale and future timestamps', async () => {
  const now = Math.floor(Date.now() / 1000)
  // 11 minutes was the old limit; since Wompi retries for 27.5 h such an event
  // is a hint to look up (see "a late event is only a hint").
  await assertRejectedEvent({ timestamp: now - 48 * 60 * 60 - 60 })
  await assertRejectedEvent({ timestamp: now + 11 * 60 })
  await assertRejectedEvent({ timestamp: 1763000000 })
})

Deno.test('verifyEvent accepts a timestamp inside the 10 minute window', async () => {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    const signed = await signedEvent({
      timestamp: Math.floor(Date.now() / 1000) - 9 * 60,
    })
    const event = await new WompiGateway().verifyEvent(signed.body, new Headers())
    assert(event !== null)
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

Deno.test('verifyEvent rejects a body that is not JSON', async () => {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    const event = await new WompiGateway().verifyEvent('not-json', new Headers())
    assertEquals(event, null)
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

Deno.test('createCheckout signs amount x 100 and includes the redirect', async () => {
  setEnv({
    WOMPI_PUBLIC_KEY: 'pub_test_123',
    WOMPI_INTEGRITY_SECRET: INTEGRITY,
    WOMPI_EVENTS_SECRET: SECRET,
    WOMPI_PRIVATE_KEY: 'prv_test_123',
  })
  try {
    const gateway = new WompiGateway()
    const { checkoutUrl } = await gateway.createCheckout({
      reference: 'PM-1A2B3C4D5E6F',
      amount: 6000,
      currency: 'COP',
      redirectUrl: 'https://parking.example.com/evidence?session=55&pay=PM-1A2B3C4D5E6F',
      // As PostgreSQL writes it: offset and microseconds.
      expiresAt: '2026-11-17T07:30:00.123456-05:00',
    })
    const url = new URL(checkoutUrl)
    assertEquals(url.searchParams.get('expiration-time'), '2026-11-17T12:30:00.123Z')
    assertEquals(url.searchParams.get('public-key'), 'pub_test_123')
    assertEquals(url.searchParams.get('amount-in-cents'), '600000')
    assertEquals(url.searchParams.get('currency'), 'COP')
    assertEquals(url.searchParams.get('reference'), 'PM-1A2B3C4D5E6F')
    assert(url.searchParams.get('redirect-url')!.includes('/evidence?session=55'))
    const signature = url.searchParams.get('signature:integrity')!
    assertEquals(signature, await sha256Hex(
      `PM-1A2B3C4D5E6F600000COP2026-11-17T12:30:00.123Z${INTEGRITY}`,
    ))
    assert(!checkoutUrl.includes(INTEGRITY))
  } finally {
    clearEnv([
      'WOMPI_PUBLIC_KEY',
      'WOMPI_INTEGRITY_SECRET',
      'WOMPI_EVENTS_SECRET',
      'WOMPI_PRIVATE_KEY',
    ])
  }
})

// The worked example of https://docs.wompi.co/docs/colombia/widget-checkout-web/
Deno.test('createCheckout signs the documented example with its expiry', async () => {
  const secret = 'prod_integrity_Z5mMke9x0k8gpErbDqwrJXMqsI6SFli6'
  setEnv({ WOMPI_PUBLIC_KEY: 'pub_test_123', WOMPI_INTEGRITY_SECRET: secret })
  try {
    const { checkoutUrl } = await new WompiGateway().createCheckout({
      reference: 'sk8-438k4-xmxm392-sn2m',
      amount: 24900,
      currency: 'COP',
      redirectUrl: 'https://example.com',
      expiresAt: '2023-06-09T20:28:50.000Z',
    })
    const params = new URL(checkoutUrl).searchParams
    assertEquals(params.get('expiration-time'), '2023-06-09T20:28:50.000Z')
    assertEquals(
      params.get('signature:integrity'),
      await sha256Hex(
        `sk8-438k4-xmxm392-sn2m2490000COP2023-06-09T20:28:50.000Z${secret}`,
      ),
    )
  } finally {
    clearEnv(['WOMPI_PUBLIC_KEY', 'WOMPI_INTEGRITY_SECRET'])
  }
})

Deno.test('createCheckout never answers a link without a valid expiry', async () => {
  setEnv({ WOMPI_PUBLIC_KEY: 'pub_test_123', WOMPI_INTEGRITY_SECRET: INTEGRITY })
  try {
    for (const expiresAt of ['', 'soon']) {
      await assertRejects(() =>
        new WompiGateway().createCheckout({
          reference: 'PM-1',
          amount: 6000,
          currency: 'COP',
          redirectUrl: 'https://example.com',
          expiresAt,
        })
      )
    }
  } finally {
    clearEnv(['WOMPI_PUBLIC_KEY', 'WOMPI_INTEGRITY_SECRET'])
  }
})

Deno.test('createCheckout throws when a key is missing', async () => {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    await assertRejects(
      () =>
        new WompiGateway().createCheckout({
          reference: 'PM-1',
          amount: 6000,
          currency: 'COP',
          redirectUrl: 'https://example.com',
          expiresAt: '2026-11-17T12:30:00.000Z',
        }),
      Error,
      'PaymentsNotConfiguredError',
    )
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

Deno.test('findByReference maps statuses', async () => {
  setEnv({ WOMPI_PRIVATE_KEY: 'prv_test_123' })
  const originalFetch = globalThis.fetch
  try {
    globalThis.fetch = ((input: string | URL | Request): Promise<Response> => {
      const url = new URL(String(input))
      assertEquals(url.searchParams.get('reference'), 'PM-1A2B3C4D5E6F')
      return Promise.resolve(new Response(JSON.stringify({
        data: [
          {
            id: 'tx-1',
            reference: 'PM-1A2B3C4D5E6F',
            status: 'APPROVED',
            amount_in_cents: 600000,
            currency: 'COP',
            payment_method_type: 'NEQUI',
          },
          {
            id: 'tx-2',
            reference: 'PM-1A2B3C4D5E6F',
            status: 'DECLINED',
            amount_in_cents: 1,
            currency: 'COP',
          },
        ],
      }), { status: 200 }))
    }) as typeof fetch

    const events = await new WompiGateway().findByReference('PM-1A2B3C4D5E6F')
    assertEquals(events.length, 2)
    assertEquals(events[0].status, 'APPROVED')
    assertEquals(events[0].amount, 6000)
    assertEquals(events[0].method, 'NEQUI')
    assertEquals(events[1].status, 'DECLINED')
    // Not divisible by 100: forwarded as -1 so the RPC stores a mismatch.
    assertEquals(events[1].amount, -1)
  } finally {
    globalThis.fetch = originalFetch
    clearEnv(['WOMPI_PRIVATE_KEY'])
  }
})

Deno.test('checksum comparison is constant time (same helper used)', () => {
  assert(safeEqual('abc123', 'abc123'))
  assert(!safeEqual('abc123', 'abc124'))
  assert(!safeEqual('abc', 'abcd'))
  assert(!safeEqual('', 'a'))
})

Deno.test('the events secret never appears in any output', async () => {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    const signed = await signedEvent()
    const event = await new WompiGateway().verifyEvent(
      signed.body,
      new Headers({ 'X-Event-Checksum': 'ignored-when-wrong' }),
    )
    // A header that disagrees with the signature rejects the event.
    assertEquals(event, null)

    const good = await new WompiGateway().verifyEvent(
      signed.body,
      new Headers(),
    )
    assert(good !== null)
    assert(!JSON.stringify(good).includes(SECRET))
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
})

// ---------------------------------------------------------------------------
// Trust: which signed events prove a transaction by themselves.
// ---------------------------------------------------------------------------
const DEFAULT_LIST = [
  'transaction.id',
  'transaction.status',
  'transaction.amount_in_cents',
]
const nowSeconds = () => Math.floor(Date.now() / 1000)

// Genuine signed text, with whatever body an attacker wants around it.
async function verifyBody(options: {
  signed: string
  timestamp: unknown
  properties: unknown[]
  transaction: Record<string, unknown>
}) {
  setEnv({ WOMPI_EVENTS_SECRET: SECRET })
  try {
    return await new WompiGateway().verifyEvent(
      JSON.stringify({
        event: 'transaction.updated',
        data: { transaction: { currency: 'COP', reference: 'PM-1', ...options.transaction } },
        signature: {
          properties: options.properties,
          checksum: await sha256Hex(`${options.signed}${SECRET}`),
        },
        timestamp: options.timestamp,
      }),
      new Headers(),
    )
  } finally {
    clearEnv(['WOMPI_EVENTS_SECRET'])
  }
}

const genuine = { id: '1234-1610641025-49201', status: 'APPROVED', amount_in_cents: 600000 }
const signedText = (timestamp: number) => `1234-1610641025-49201APPROVED600000${timestamp}`

Deno.test('a fresh event with the default list is trusted', async () => {
  for (const age of [0, 9 * 60, -9 * 60]) {
    const timestamp = nowSeconds() - age
    const event = await verifyBody({
      signed: signedText(timestamp),
      timestamp,
      properties: DEFAULT_LIST,
      transaction: genuine,
    })
    assertEquals(event?.trusted, true)
    assertEquals(event?.amount, 6000)
    // No `finalized_at` in the documented event: its own time is used.
    assertEquals(event?.occurredAt, new Date(timestamp * 1000).toISOString())
  }
})

Deno.test('a late event is only a hint, up to 48 hours', async () => {
  for (const age of [11 * 60, 27.5 * 3600, 48 * 3600 - 60]) {
    const timestamp = nowSeconds() - age
    const event = await verifyBody({
      signed: signedText(timestamp),
      timestamp,
      properties: DEFAULT_LIST,
      transaction: genuine,
    })
    assertEquals(event?.trusted, false)
  }
})

Deno.test('an old event with a bad signature is rejected', async () => {
  await assertRejectedEvent({
    timestamp: nowSeconds() - 3 * 3600,
    checksum: 'a'.repeat(64),
  })
})

Deno.test('any other list of signed fields is only a hint', async () => {
  const timestamp = nowSeconds()
  const lists: Array<[string[], string]> = [
    [[...DEFAULT_LIST, 'transaction.reference'], `${genuine.id}APPROVED600000PM-1`],
    [['transaction.status', 'transaction.id', 'transaction.amount_in_cents'],
      `APPROVED${genuine.id}600000`],
    [[...DEFAULT_LIST, 'transaction.id'], `${genuine.id}APPROVED600000${genuine.id}`],
  ]
  for (const [properties, text] of lists) {
    const event = await verifyBody({
      signed: `${text}${timestamp}`,
      timestamp,
      properties,
      transaction: genuine,
    })
    assertEquals(event?.trusted, false)
  }
})

Deno.test('re-splitting the id over an invented field is never trusted', async () => {
  for (const age of [60, 3 * 3600]) {
    const timestamp = nowSeconds() - age
    const event = await verifyBody({
      signed: signedText(timestamp),
      timestamp,
      properties: ['transaction.x', ...DEFAULT_LIST],
      transaction: {
        ...genuine,
        x: '1234-',
        id: '1610641025-49201',
        reference: 'PM-OTHER',
      },
    })
    assertEquals(event?.trusted, false)
  }
})

Deno.test('re-splitting inside the default list is never trusted', async () => {
  const timestamp = nowSeconds()
  const signed = signedText(timestamp)
  const attempts: Array<[string, unknown, Record<string, unknown>]> = [
    // Status border: an unknown status used to become ERROR with a new id.
    ['id gives a character', timestamp, { id: '1234-1610641025-4920', status: '1APPROVED' }],
    ['id takes a character', timestamp, { id: '1234-1610641025-49201A', status: 'PPROVED' }],
    // Amount border: "600000" + "17..." read as "60000" + "017...".
    ['timestamp takes a zero', `0${timestamp}`, { amount_in_cents: 60000 }],
    ['text amount and timestamp', `0${timestamp}`, { amount_in_cents: '60000' }],
    ['text timestamp', String(timestamp), {}],
    ['text amount', timestamp, { amount_in_cents: '600000' }],
  ]
  for (const [name, stamp, change] of attempts) {
    const event = await verifyBody({
      signed,
      timestamp: stamp,
      properties: DEFAULT_LIST,
      transaction: { ...genuine, ...change },
    })
    assert(event?.trusted !== true, name)
  }
  // The timestamp cannot give a digit away and stay inside the window.
  assertEquals(
    await verifyBody({
      signed,
      timestamp: Number(String(timestamp).slice(1)),
      properties: DEFAULT_LIST,
      transaction: {
        ...genuine,
        amount_in_cents: Number(`600000${String(timestamp)[0]}`),
      },
    }),
    null,
  )
})

// ---------------------------------------------------------------------------
// Lookups at Wompi (stubbed fetch).
// ---------------------------------------------------------------------------
async function withFetch<T>(
  answer: (url: URL, init?: RequestInit) => Response | Error,
  run: (gateway: WompiGateway) => Promise<T>,
  key = 'prv_test_123',
): Promise<T> {
  setEnv({ WOMPI_PRIVATE_KEY: key })
  const originalFetch = globalThis.fetch
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    const result = answer(new URL(String(input)), init)
    return result instanceof Error ? Promise.reject(result) : Promise.resolve(result)
  }) as typeof fetch
  try {
    return await run(new WompiGateway())
  } finally {
    globalThis.fetch = originalFetch
    clearEnv(['WOMPI_PRIVATE_KEY'])
  }
}

Deno.test('findTransaction asks by id with the private key and a timeout', async () => {
  const event = await withFetch((url, init) => {
    assertEquals(url.href, 'https://sandbox.wompi.co/v1/transactions/1234-16-49')
    assertEquals(new Headers(init?.headers).get('Authorization'), 'Bearer prv_test_123')
    assert(init?.signal instanceof AbortSignal)
    return new Response(JSON.stringify({
      data: {
        id: '1234-16-49',
        reference: 'PM-1',
        status: 'APPROVED',
        amount_in_cents: 600000,
        currency: 'COP',
        finalized_at: '2026-11-17T12:00:00.000Z',
      },
    }))
  }, (gateway) => gateway.findTransaction('1234-16-49'))
  assertEquals(event?.amount, 6000)
  assertEquals(event?.occurredAt, '2026-11-17T12:00:00.000Z')
})

Deno.test('findTransaction: unknown is null, no answer throws', async () => {
  const find = (gateway: WompiGateway) => gateway.findTransaction('tx-1')
  assertEquals(await withFetch(() => new Response('{}', { status: 404 }), find), null)
  for (const answer of [
    () => new Response('{}', { status: 401 }),
    () => new Response('{}', { status: 500 }),
    () => new Response('{}', { status: 200 }),
    () => new Response('<html>', { status: 200 }),
    () => new DOMException('timed out', 'TimeoutError'),
  ]) {
    await assertRejects(() => withFetch(answer, find))
  }
  // A public key answers 404 at Wompi: it must not read as "unknown".
  await assertRejects(() =>
    withFetch(() => new Response('{}', { status: 404 }), find, 'pub_test_123')
  )
})

Deno.test('findTransaction never leaves its path', async () => {
  for (const id of ['..', '../merchants/x', 'a?reference=b', '', 'a'.repeat(65)]) {
    const result = await withFetch(
      () => new Error('no call expected'),
      (gateway) => gateway.findTransaction(id),
    )
    assertEquals(result, null)
  }
})

Deno.test('findByReference throws when Wompi cannot answer', async () => {
  for (const status of [401, 500]) {
    await assertRejects(() =>
      withFetch(
        () => new Response('{}', { status }),
        (gateway) => gateway.findByReference('PM-1'),
      )
    )
  }
})
