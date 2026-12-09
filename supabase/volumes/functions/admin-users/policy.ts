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
