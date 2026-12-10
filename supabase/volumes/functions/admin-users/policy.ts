// Pure input/authorization rules for admin-users, kept free of Deno.env and
// network so they are unit-testable.

export type Role = 'admin' | 'operator'

export function parseRole(value: unknown, fallback?: Role): Role {
  if (value === undefined && fallback !== undefined) return fallback
  if (value === 'admin' || value === 'operator') return value
  throw new Error('InvalidRoleError')
}

// No silent default to lot 1: an omitted lot must not grant a site.
export function parseLotId(value: unknown): number {
  const lot = typeof value === 'string' && value.trim() !== ''
    ? Number(value)
    : value
  if (typeof lot === 'number' && Number.isInteger(lot) && lot > 0) return lot
  throw new Error('LotRequiredError')
}

export function assertSharesAdminLot(
  callerAdminLots: number[],
  targetLots: number[],
): void {
  const mine = new Set(callerAdminLots)
  if (!targetLots.some((lot) => mine.has(lot))) {
    throw new Error('LotAccessDeniedError')
  }
}

// Platform admin (users.is_platform_admin) vs lot admin (lot_members admin
// rows). users.role is only a UI hint and never grants anything here.
export interface Actor {
  platform: boolean
  adminLots: number[]
}

export interface Target {
  platform: boolean
  lots: number[]
}

export function isAdminCaller(actor: Actor): boolean {
  return actor.platform || actor.adminLots.length > 0
}

// Deleting a GoTrue account is installation-wide: platform only.
export function assertPlatformAdmin(actor: Actor): void {
  if (!actor.platform) throw new Error('AdminRequiredError')
}

export function assertCanAssignLot(actor: Actor, lotId: number): void {
  if (actor.platform) return
  if (!actor.adminLots.includes(lotId)) throw new Error('LotAccessDeniedError')
}

// A lot admin manages a profile only when EVERY lot of the target is one it
// administers and the target is not a platform admin: sharing one lot is not
// enough, or a PIN reset would hand over the target's other lots.
export function assertCanManageTarget(actor: Actor, target: Target): void {
  if (actor.platform) return
  const mine = new Set(actor.adminLots)
  const inside = target.lots.length > 0 &&
    target.lots.every((lot) => mine.has(lot))
  if (target.platform || !inside) throw new Error('LotAccessDeniedError')
}

// Credentials: platform admins keep the shared-admin-lot rule; lot admins
// need the full manage rule.
export function assertCanChangeCredentials(actor: Actor, target: Target): void {
  if (actor.platform) {
    assertSharesAdminLot(actor.adminLots, target.lots)
    return
  }
  assertCanManageTarget(actor, target)
}

export interface NewUserInput {
  username: string
  pin: string
  role: Role
  lotId: number
  displayName: string
}

// GoTrue payload for a new staff user. `initial_lot_id` travels in
// `app_metadata` (service-role only: clients cannot write it), which the
// profile trigger reads to join the requested lot instead of lot 1.
export function newUserAuthPayload(input: NewUserInput): Record<string, unknown> {
  return {
    email: `${input.username}@parking.local`,
    password: input.pin,
    email_confirm: true,
    app_metadata: { role: input.role, initial_lot_id: input.lotId },
    user_metadata: { display_name: input.displayName },
  }
}
