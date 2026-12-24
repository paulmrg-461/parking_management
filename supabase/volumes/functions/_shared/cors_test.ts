import { assert, assertEquals } from 'jsr:@std/assert@^1'
import { checkoutCors, staffCorsHeaders } from './cors.ts'
import { OWN_CORS_FUNCTIONS, withFunctionCors } from './function_cors.ts'

const withOrigin = (origin?: string) =>
  new Request('https://x.test/', origin ? { headers: { origin } } : {})

Deno.test('staffCorsHeaders echoes only allowlisted origins', () => {
  const env = 'https://app.example.com, https://admin.example.com'
  const ok = staffCorsHeaders(withOrigin('https://admin.example.com'), env)
  assertEquals(ok['Access-Control-Allow-Origin'], 'https://admin.example.com')
  assertEquals(ok['Vary'], 'Origin')
})

Deno.test('staffCorsHeaders omits the origin header for others', () => {
  const env = 'https://app.example.com'
  const bad = staffCorsHeaders(withOrigin('https://evil.test'), env)
  assertEquals('Access-Control-Allow-Origin' in bad, false)
  const none = staffCorsHeaders(withOrigin(), env)
  assertEquals('Access-Control-Allow-Origin' in none, false)
})

Deno.test('staffCorsHeaders falls back to * when unset', () => {
  const headers = staffCorsHeaders(withOrigin('https://a.test'), '')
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

Deno.test('staffCorsHeaders tolerates a trailing slash and ignores bad entries', () => {
  const headers = staffCorsHeaders(withOrigin(WEB), `*, ${WEB}/`)
  assertEquals(headers['Access-Control-Allow-Origin'], WEB)
  const bad = staffCorsHeaders(withOrigin(EVIL), '*')
  assertEquals(bad['Access-Control-Allow-Origin'], undefined)
})

Deno.test('both policies allow what the web client sends and cache the preflight', () => {
  const policies = [
    staffCorsHeaders(withOrigin(WEB), ''),
    staffCorsHeaders(withOrigin(WEB), WEB),
    checkoutCors(withOrigin(WEB), { allowedOrigins: '', redirectBase: WEB }).headers,
  ]
  for (const headers of policies) {
    const allowed = headers['Access-Control-Allow-Headers'].split(', ')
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
    assertEquals(headers['Access-Control-Allow-Methods'], 'POST, OPTIONS')
    assertEquals(headers['Access-Control-Max-Age'], '3600')
  }
})

// Envoy's virtual host echoes any origin and answers preflights itself, which
// would override the policies above. A template refresh must keep the opt-out,
// and the router must cover exactly the functions that opted out.
Deno.test('the gateway leaves CORS to the functions that own it', async () => {
  const template = await Deno.readTextFile(
    new URL('../../api/envoy/lds.template.yaml', import.meta.url),
  )
  const own = template.indexOf('- name: functions-v1-own-cors')
  const all = template.indexOf('- name: functions-v1-all')
  assert(own > 0 && own < all, 'the own-CORS route must win over the catch-all')
  const route = template.slice(own, all)
  assert(route.includes(`"/functions/v1/(${OWN_CORS_FUNCTIONS.join('|')})(/.*)?"`))
  assert(/envoy\.filters\.http\.cors:\s+'@type': >-\s+\S+FilterConfig\s+disabled: true/.test(route))
})

const env = (name: string) =>
  ({ ALLOWED_ORIGINS: WEB, PAYMENT_REDIRECT_BASE_URL: 'https://pay.example.com' })[name]
const call = (fn: string, origin: string) =>
  new Request(`https://x.test/${fn}`, { method: 'POST', headers: { origin } })
const unauthorized = () =>
  Response.json({ message: 'Invalid JWT' }, {
    status: 401,
    headers: { 'Access-Control-Expose-Headers': 'sb-error-code' },
  })

Deno.test('withFunctionCors makes a router 401 readable for the allowed origin', async () => {
  const cases = [
    ['admin-users', WEB],
    ['report-assistant', WEB],
    ['payment-intent', 'https://pay.example.com'],
    ['pass-renewal-intent', 'https://pay.example.com'],
  ]
  for (const [fn, origin] of cases) {
    const ok = withFunctionCors(call(fn, origin), unauthorized(), env)
    assertEquals(ok.status, 401)
    assertEquals(ok.headers.get('Access-Control-Allow-Origin'), origin, fn)
    assertEquals(ok.headers.get('Access-Control-Expose-Headers'), 'sb-error-code')
    assertEquals((await ok.json()).message, 'Invalid JWT')
    const other = withFunctionCors(call(fn, EVIL), unauthorized(), env)
    assertEquals(other.headers.get('Access-Control-Allow-Origin'), null, fn)
  }
})

Deno.test('withFunctionCors leaves other functions and answered requests alone', () => {
  const webhook = unauthorized()
  assertEquals(withFunctionCors(call('payment-webhook', WEB), webhook, env), webhook)
  // The function already refused this origin: the router must not add to it.
  const answered = new Response('data: x', {
    headers: staffCorsHeaders(withOrigin(EVIL), WEB),
  })
  assertEquals(withFunctionCors(call('admin-users', EVIL), answered, env), answered)
})
