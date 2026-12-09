import { assert, assertEquals } from 'jsr:@std/assert@^1'
import { clientIp, createRateLimiter } from './rate_limit.ts'

Deno.test('allows a burst up to capacity then blocks', () => {
  const limiter = createRateLimiter({ capacity: 3, refillPerSecond: 1, now: () => 0 })
  assertEquals([1, 2, 3, 4].map(() => limiter.allow('a')), [true, true, true, false])
})

Deno.test('refills over time', () => {
  let t = 0
  const limiter = createRateLimiter({ capacity: 1, refillPerSecond: 1, now: () => t })
  assert(limiter.allow('a'))
  assert(!limiter.allow('a'))
  t = 1000
  assert(limiter.allow('a'))
})

Deno.test('keys are independent and memory is bounded', () => {
  const limiter = createRateLimiter({
    capacity: 1,
    refillPerSecond: 0,
    maxKeys: 2,
    now: () => 0,
  })
  assert(limiter.allow('a'))
  assert(limiter.allow('b'))
  assert(limiter.allow('c')) // evicts 'a'
  assert(limiter.allow('a')) // fresh bucket again
  assert(!limiter.allow('c'))
})

Deno.test('clientIp takes the first forwarded hop', () => {
  const h = new Headers({ 'x-forwarded-for': '1.2.3.4, 10.0.0.1' })
  assertEquals(clientIp(h), '1.2.3.4')
  assertEquals(clientIp(new Headers({ 'x-real-ip': '5.6.7.8' })), '5.6.7.8')
  assertEquals(clientIp(new Headers()), 'unknown')
})
