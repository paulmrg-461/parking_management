import { assertEquals, assertThrows } from 'jsr:@std/assert@^1'
import {
  type Actor,
  assertCanAssignLot,
  assertCanChangeCredentials,
  assertCanManageTarget,
  assertPlatformAdmin,
  assertSharesAdminLot,
  isAdminCaller,
  newUserAuthPayload,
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

const platform: Actor = { platform: true, adminLots: [1] }
const lotAdmin: Actor = { platform: false, adminLots: [1, 3] }

Deno.test('isAdminCaller: platform admins or admins of at least one lot', () => {
  assertEquals(isAdminCaller(platform), true)
  assertEquals(isAdminCaller({ platform: true, adminLots: [] }), true)
  assertEquals(isAdminCaller(lotAdmin), true)
  // users.role = 'admin' alone (no admin lot, not platform) is not enough.
  assertEquals(isAdminCaller({ platform: false, adminLots: [] }), false)
})

Deno.test('assertPlatformAdmin: delete is platform-only', () => {
  assertPlatformAdmin(platform)
  assertThrows(() => assertPlatformAdmin(lotAdmin), Error, 'AdminRequiredError')
})

Deno.test('assertCanAssignLot: lot admins create/assign only in their lots', () => {
  assertCanAssignLot(platform, 42)
  assertCanAssignLot(lotAdmin, 3)
  assertThrows(() => assertCanAssignLot(lotAdmin, 2), Error, 'LotAccessDeniedError')
  assertThrows(
    () => assertCanAssignLot({ platform: false, adminLots: [] }, 1),
    Error,
    'LotAccessDeniedError',
  )
})

Deno.test('assertCanManageTarget: platform admins manage anyone', () => {
  assertCanManageTarget(platform, { platform: true, lots: [9] })
  assertCanManageTarget(platform, { platform: false, lots: [] })
})

Deno.test('assertCanManageTarget: lot admin manages users fully inside its lots', () => {
  assertCanManageTarget(lotAdmin, { platform: false, lots: [1] })
  assertCanManageTarget(lotAdmin, { platform: false, lots: [1, 3] })
})

Deno.test('Security: a lot admin cannot reach another lot through a shared user', () => {
  // Shares lot 1 but also works in lot 2: a PIN reset would hand lot 2 over.
  assertThrows(
    () => assertCanManageTarget(lotAdmin, { platform: false, lots: [1, 2] }),
    Error,
    'LotAccessDeniedError',
  )
  assertThrows(
    () => assertCanManageTarget(lotAdmin, { platform: false, lots: [2] }),
    Error,
    'LotAccessDeniedError',
  )
  // Orphan profiles (no lot) are platform business.
  assertThrows(
    () => assertCanManageTarget(lotAdmin, { platform: false, lots: [] }),
    Error,
    'LotAccessDeniedError',
  )
})

Deno.test('Security: a lot admin cannot touch a platform admin', () => {
  assertThrows(
    () => assertCanManageTarget(lotAdmin, { platform: true, lots: [1] }),
    Error,
    'LotAccessDeniedError',
  )
})

Deno.test('assertCanChangeCredentials: platform still needs a shared admin lot', () => {
  assertCanChangeCredentials(platform, { platform: false, lots: [1, 5] })
  assertThrows(
    () => assertCanChangeCredentials(platform, { platform: false, lots: [5] }),
    Error,
    'LotAccessDeniedError',
  )
  assertCanChangeCredentials(lotAdmin, { platform: false, lots: [3] })
  assertThrows(
    () => assertCanChangeCredentials(lotAdmin, { platform: false, lots: [3, 4] }),
    Error,
    'LotAccessDeniedError',
  )
})

Deno.test('the new-user payload carries the initial lot in app_metadata', () => {
  const payload = newUserAuthPayload({
    username: 'desk',
    pin: '123456',
    role: 'operator',
    lotId: 7,
    displayName: 'Desk',
  })
  assertEquals(payload.email, 'desk@parking.local')
  assertEquals(payload.email_confirm, true)
  assertEquals(payload.app_metadata, { role: 'operator', initial_lot_id: 7 })
  assertEquals(payload.user_metadata, { display_name: 'Desk' })
})

Deno.test('the initial lot never travels in user_metadata', () => {
  const payload = newUserAuthPayload({
    username: 'desk',
    pin: '123456',
    role: 'admin',
    lotId: 2,
    displayName: 'Desk',
  })
  const metadata = payload.user_metadata as Record<string, unknown>
  assertEquals(metadata.initial_lot_id, undefined)
  assertEquals(Object.keys(metadata), ['display_name'])
})
