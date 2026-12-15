import { assertEquals } from 'jsr:@std/assert@^1'
import { parseEvidenceRequest } from './request.ts'

const token = 'a1'.repeat(16)

Deno.test('token from the query is normalized', () => {
  const q = new URLSearchParams({ t: ` ${token.toUpperCase()} ` })
  assertEquals(parseEvidenceRequest(q, null), { kind: 'token', token })
})

Deno.test('token from the POST body', () => {
  assertEquals(parseEvidenceRequest(new URLSearchParams(), { t: token }), {
    kind: 'token',
    token,
  })
})

Deno.test('malformed token is rejected and never falls back to legacy', () => {
  const q = new URLSearchParams({ t: 'zz', session: '4', plate: 'ABC123' })
  assertEquals(parseEvidenceRequest(q, null), null)
})

Deno.test('legacy id + plate still works', () => {
  const q = new URLSearchParams({ session: '43', plate: 'abc 123' })
  assertEquals(parseEvidenceRequest(q, null), { kind: 'legacy', id: 43, plate: 'ABC123' })
  assertEquals(parseEvidenceRequest(new URLSearchParams(), { session: 43, plate: 'abc123' }), {
    kind: 'legacy',
    id: 43,
    plate: 'ABC123',
  })
})

Deno.test('legacy rejects bad ids and short plates', () => {
  assertEquals(parseEvidenceRequest(new URLSearchParams({ session: '0', plate: 'ABC' }), null), null)
  assertEquals(parseEvidenceRequest(new URLSearchParams({ session: '3', plate: 'AB' }), null), null)
  assertEquals(parseEvidenceRequest(new URLSearchParams(), null), null)
})
