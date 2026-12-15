import { assertEquals } from 'jsr:@std/assert@^1'
import { staffCorsHeaders } from './cors.ts'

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
