import { assertEquals } from 'jsr:@std/assert@^1'
import { checkServiceKey } from './service_auth.ts'

const req = (authorization?: string) =>
  new Request('https://x.test/', {
    method: 'POST',
    headers: authorization ? { authorization } : {},
  })

Deno.test('checkServiceKey answers 503 when the key is not configured', () => {
  assertEquals(checkServiceKey(req('Bearer undefined'), ''), 503)
  assertEquals(checkServiceKey(req('Bearer '), ''), 503)
  assertEquals(checkServiceKey(req(), ''), 503)
})

Deno.test('checkServiceKey answers 403 for a wrong or missing bearer', () => {
  assertEquals(checkServiceKey(req('Bearer nope'), 'secret'), 403)
  assertEquals(checkServiceKey(req('secret'), 'secret'), 403)
  assertEquals(checkServiceKey(req(), 'secret'), 403)
})

Deno.test('checkServiceKey accepts the exact bearer', () => {
  assertEquals(checkServiceKey(req('Bearer secret'), 'secret'), null)
})
