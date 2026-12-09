import { assertEquals, assertThrows } from 'jsr:@std/assert@^1'
import {
  assertSharesAdminLot,
  parseLotId,
  parseRole,
} from './policy.ts'

Deno.test('parseRole accepts only admin and operator', () => {
  assertEquals(parseRole('admin'), 'admin')
  assertEquals(parseRole('operator'), 'operator')
  for (const bad of ['superadmin', 'ADMIN', '', 1, {}, ['admin']]) {
    assertThrows(() => parseRole(bad), Error, 'InvalidRoleError')
  }
})

Deno.test('parseRole can default only when explicitly allowed', () => {
  assertEquals(parseRole(undefined, 'operator'), 'operator')
  assertThrows(() => parseRole(undefined), Error, 'InvalidRoleError')
  assertThrows(() => parseRole('root', 'operator'), Error, 'InvalidRoleError')
})

Deno.test('parseLotId requires a positive integer', () => {
  assertEquals(parseLotId(3), 3)
  assertEquals(parseLotId('7'), 7)
  for (const bad of [undefined, null, '', 0, -1, 1.5, 'x', NaN]) {
    assertThrows(() => parseLotId(bad), Error, 'LotRequiredError')
  }
})

Deno.test('assertSharesAdminLot needs an overlapping lot', () => {
  assertSharesAdminLot([1, 2], [2, 9])
  assertThrows(() => assertSharesAdminLot([1], [2]), Error, 'LotAccessDeniedError')
  assertThrows(() => assertSharesAdminLot([1], []), Error, 'LotAccessDeniedError')
  assertThrows(() => assertSharesAdminLot([], [1]), Error, 'LotAccessDeniedError')
})
