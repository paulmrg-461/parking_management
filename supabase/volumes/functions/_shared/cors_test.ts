import { assert, assertEquals } from 'jsr:@std/assert@^1'
import { checkoutCors, staffCorsHeaders } from './cors.ts'

const OPTS = { allowHeaders: 'authorization, content-type' }
const withOrigin = (origin?: string) =>
  new Request('https://x.test/', origin ? { headers: { origin } } : {})

Deno.test('staffCorsHeaders echoes only allowlisted origins', () => {
  const env = 'https://app.example.com, https://admin.example.com'
  const ok = staffCorsHeaders(withOrigin('https://admin.example.com'), env, OPTS)
  assertEquals(ok['Access-Control-Allow-Origin'], 'https://admin.example.com')
  assertEquals(ok['Vary'], 'Origin')
})

Deno.test('staffCorsHeaders omits the origin header for others', () => {
  const env = 'https://app.example.com'
  const bad = staffCorsHeaders(withOrigin('https://evil.test'), env, OPTS)
  assertEquals('Access-Control-Allow-Origin' in bad, false)
  const none = staffCorsHeaders(withOrigin(), env, OPTS)
  assertEquals('Access-Control-Allow-Origin' in none, false)
})

Deno.test('staffCorsHeaders falls back to * when unset', () => {
  const headers = staffCorsHeaders(withOrigin('https://a.test'), '', OPTS)
  assertEquals(headers['Access-Control-Allow-Origin'], '*')
})

const WEB = 'https://parking.example.com'
const EVIL = 'https://evil.test'
const allowOf = (cors: { headers: Record<string, string> }) =>
  cors.headers['Access-Control-Allow-Origin']

Deno.test('checkoutCors falls back to the origin of the redirect base', () => {
  for (const redirectBase of [WEB, `${WEB}/`, `${WEB}/app/`, ' HTTPS://Parking.Example.com:443 ']) {
    const config = { allowedOrigins: '', redirectBase }
    const own = checkoutCors(withOrigin(WEB), config)
    assertEquals(allowOf(own), WEB, redirectBase)
    assertEquals(own.headers['Vary'], 'Origin')
    assertEquals(own.refused, false)
    const other = checkoutCors(withOrigin(EVIL), config)
    assertEquals(allowOf(other), undefined)
    assertEquals(other.headers['Vary'], 'Origin')
    assertEquals(other.refused, true)
  }
})

Deno.test('checkoutCors: PUBLIC_ALLOWED_ORIGINS replaces the redirect base', () => {
  const config = {
    allowedOrigins: 'https://pay.example.com/, http://localhost:5173',
    redirectBase: WEB,
  }
  for (const origin of ['https://pay.example.com', 'http://localhost:5173']) {
    assertEquals(allowOf(checkoutCors(withOrigin(origin), config)), origin)
  }
  for (const origin of [WEB, 'http://localhost:5174', 'https://pay.example.com.evil.test', 'null']) {
    const cors = checkoutCors(withOrigin(origin), config)
    assertEquals(cors.refused, true, origin)
    assertEquals(allowOf(cors), undefined, origin)
  }
})

Deno.test('checkoutCors ignores invalid entries and never opens up', () => {
  const mixed = { allowedOrigins: `*, not a url, file:///tmp, ${WEB}`, redirectBase: '' }
  assertEquals(allowOf(checkoutCors(withOrigin(WEB), mixed)), WEB)
  for (const allowedOrigins of ['*', 'parking.example.com', 'file:///tmp']) {
    // Set but unusable: fail closed, also for the redirect base.
    for (const origin of [EVIL, WEB, 'null']) {
      const cors = checkoutCors(withOrigin(origin), { allowedOrigins, redirectBase: WEB })
      assertEquals(cors.refused, true, `${allowedOrigins} ${origin}`)
      assertEquals(allowOf(cors), undefined)
    }
  }
  const badBase = { allowedOrigins: '', redirectBase: 'parking.example.com' }
  assertEquals(checkoutCors(withOrigin(EVIL), badBase).refused, true)
})

Deno.test('checkoutCors lets requests without an Origin through', () => {
  const cors = checkoutCors(withOrigin(), { allowedOrigins: '', redirectBase: WEB })
  assertEquals(cors.refused, false)
  assertEquals(allowOf(cors), undefined)
})

Deno.test('checkoutCors allows every header the web client sends', () => {
  const cors = checkoutCors(withOrigin(WEB), { allowedOrigins: '', redirectBase: WEB })
  const allowed = cors.headers['Access-Control-Allow-Headers'].split(', ')
  for (
    const name of [
      'authorization',
      'apikey',
      'content-type',
      'x-client-info',
      // Set on the whole SupabaseClient by lib/app/di/injection.dart.
      'x-lot-id',
      'x-versioned-write',
    ]
  ) assert(allowed.includes(name), name)
})

// Envoy's virtual host echoes any origin and answers preflights itself, which
// would override the policy above. A template refresh must keep the opt-out.
Deno.test('the gateway leaves CORS of the checkout functions to them', async () => {
  const template = await Deno.readTextFile(
    new URL('../../api/envoy/lds.template.yaml', import.meta.url),
  )
  const checkout = template.indexOf('- name: functions-v1-checkout')
  const all = template.indexOf('- name: functions-v1-all')
  assert(checkout > 0 && checkout < all, 'checkout route must win over the catch-all')
  const route = template.slice(checkout, all)
  assert(route.includes('/functions/v1/(payment-intent|pass-renewal-intent)(/.*)?'))
  assert(/envoy\.filters\.http\.cors:\s+'@type': >-\s+\S+FilterConfig\s+disabled: true/.test(route))
})
