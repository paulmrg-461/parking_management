// Tests for the public-booking Edge Function (fetch stubbed, no network).

import { assertEquals } from 'jsr:@std/assert@^1'
import { handle } from './index.ts'

const SECRET = 'turnstile-secret-value'
const VERDICT = { success: true }

type Sent = { url: string; body: string }

async function call(
  body: unknown,
  options: { secret?: string; method?: string } = {},
): Promise<{ response: Response; text: string; sent: Sent[]; logs: string[] }> {
  const sent: Sent[] = []
  const logs: string[] = []
  const originalFetch = globalThis.fetch
  const originalLog = console.log
  globalThis.fetch = (input, init) => {
    const url = String(input)
    const { body = '' } = (init ?? {}) as { body?: unknown }
    sent.push({ url, body: String(body) })
    const answer = url.includes('siteverify') ? VERDICT : { id: 5 }
    return Promise.resolve(Response.json(answer))
  }
  console.log = (line: string) => logs.push(line)
  try {
    const method = options.method ?? 'POST'
    const response = await handle(
      new Request('https://fn.test/public-booking', {
        method,
        body: method === 'POST' ? JSON.stringify(body) : undefined,
      }),
      options.secret ?? '',
    )
    return { response, text: await response.text(), sent, logs }
  } finally {
    globalThis.fetch = originalFetch
    console.log = originalLog
  }
}

const booking = {
  lot_id: 1,
  plate: 'ABC123',
  category_id: 2,
  until: '2026-12-24T12:00:00Z',
  name: 'Ana',
  phone: '3001112233',
}

for (const configured of [true, false]) {
  Deno.test(`captcha_status answers only a boolean (${configured})`, async () => {
    const { response, text, sent, logs } = await call(
      { action: 'captcha_status' },
      { secret: configured ? SECRET : '' },
    )

    assertEquals(response.status, 200)
    assertEquals(JSON.parse(text), { captcha_configured: configured })
    assertEquals(sent, [], 'no database or Cloudflare call')
    assertEquals(logs.join().includes(SECRET), false)
    assertEquals(JSON.parse(logs[0]).outcome, 'status')
  })
}

Deno.test('captcha_status keeps the method guard of the other calls', async () => {
  const { response, sent } = await call(null, { secret: SECRET, method: 'GET' })
  assertEquals(response.status, 405)
  assertEquals(sent.length, 0)
})

Deno.test('an unknown action is still refused without any call', async () => {
  const { response, text, sent } = await call({ action: 'status' })
  assertEquals(response.status, 400)
  assertEquals(JSON.parse(text).message, 'InvalidDataError')
  assertEquals(sent.length, 0)
})

Deno.test('an app without `action` still books (anonymous RPC)', async () => {
  const { response, text, sent, logs } = await call(booking)
  assertEquals(response.status, 200)
  assertEquals(JSON.parse(text), { id: 5 })
  assertEquals(sent.length, 1)
  assertEquals(sent[0].url.endsWith('/rpc/public_create_reservation'), true)
  assertEquals(JSON.parse(logs[0]).outcome, 'booked')
})

Deno.test('with the secret a booking needs a token', async () => {
  const { response, text, sent } = await call(booking, { secret: SECRET })
  assertEquals(response.status, 400)
  assertEquals(JSON.parse(text).message, 'CaptchaRequiredError')
  assertEquals(sent.length, 0)
})

Deno.test('with the secret a verified booking uses the verified RPC', async () => {
  const { response, sent } = await call(
    { ...booking, captcha_token: 'token' },
    { secret: SECRET },
  )
  assertEquals(response.status, 200)
  assertEquals(sent.length, 2)
  assertEquals(new URLSearchParams(sent[0].body).get('secret'), SECRET)
  assertEquals(
    sent[1].url.endsWith('/rpc/public_create_reservation_verified'),
    true,
  )
})
