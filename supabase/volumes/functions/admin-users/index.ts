// Admin-only user management on top of GoTrue.
//
// The service-role key never reaches the Flutter client: this function
// verifies the caller with their own JWT, checks the local profile and lot
// memberships, and only then calls the GoTrue admin API.
//
// Platform admins (users.is_platform_admin) manage every user; lot admins
// (lot_members.role = 'admin') create, update and reset the PIN of users
// whose lots are all lots they administer, and never touch a platform
// admin. Deleting an account is platform-only (policy.ts).

import { staffCorsHeaders } from '../_shared/cors.ts'
import {
  type Actor,
  assertCanAssignLot,
  assertCanChangeCredentials,
  assertCanManageTarget,
  assertPlatformAdmin,
  isAdminCaller,
  parseLotId,
  parseRole,
  type Target,
} from './policy.ts'

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
const ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY')!
const ALLOWED_ORIGINS = Deno.env.get('ALLOWED_ORIGINS') ?? ''

function json(
  body: unknown,
  status = 200,
  cors: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  })
}

async function lotsOf(userId: number, adminOnly: boolean): Promise<number[]> {
  const roleFilter = adminOnly ? '&role=eq.admin' : ''
  const { response, body } = await rest(
    `lot_members?user_id=eq.${userId}${roleFilter}&select=lot_id`,
  )
  if (!response.ok || !Array.isArray(body)) throw new Error('InternalError')
  return body.map((row: { lot_id: unknown }) => Number(row.lot_id))
}

interface Caller {
  authId: string
  id: number
  actor: Actor
}

async function targetOf(id: number): Promise<Target> {
  const { response, body } = await rest(
    `users?id=eq.${id}&select=is_platform_admin`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  return {
    platform: body[0].is_platform_admin === true,
    lots: await lotsOf(id, false),
  }
}

async function rest(path: string, init: RequestInit = {}, key = SERVICE_KEY) {
  const response = await fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: key,
      Authorization: `Bearer ${key}`,
      'Content-Type': 'application/json',
      ...(init.headers ?? {}),
    },
  })
  const text = await response.text()
  return { response, body: text ? JSON.parse(text) : null }
}

async function auth(path: string, init: RequestInit = {}) {
  const response = await fetch(`${SUPABASE_URL}/auth/v1/${path}`, {
    ...init,
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      'Content-Type': 'application/json',
      ...(init.headers ?? {}),
    },
  })
  const text = await response.text()
  return { response, body: text ? JSON.parse(text) : null }
}

async function callerId(req: Request): Promise<string> {
  const authorization = req.headers.get('authorization') ?? ''
  if (!authorization.toLowerCase().startsWith('bearer ')) {
    throw new Error('AuthenticationError')
  }
  const response = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: ANON_KEY, Authorization: authorization },
  })
  if (!response.ok) {
    throw new Error('InvalidTokenError')
  }
  const user = await response.json()
  return user.id
}

// users.role is a UI hint: authority comes from is_platform_admin and the
// caller's lot_members admin rows.
async function requireAdmin(req: Request): Promise<Caller> {
  const authId = await callerId(req)
  const { response, body } = await rest(
    `users?auth_user_id=eq.${authId}&select=id,is_active,is_platform_admin`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('InvalidTokenError')
  }
  if (!body[0].is_active) {
    throw new Error('InvalidTokenError')
  }
  const id = Number(body[0].id)
  const actor: Actor = {
    platform: body[0].is_platform_admin === true,
    adminLots: await lotsOf(id, true),
  }
  if (!isAdminCaller(actor)) {
    throw new Error('AdminRequiredError')
  }
  return { authId, id, actor }
}

async function auditUser(
  actorId: number | null,
  action: 'insert' | 'update' | 'delete',
  targetId: number | null,
  before: Record<string, unknown> | null,
  after: Record<string, unknown> | null,
) {
  if (actorId == null) return
  await rest('audit_log', {
    method: 'POST',
    headers: { Prefer: 'return=minimal' },
    body: JSON.stringify([
      {
        actor_id: actorId,
        action,
        table_name: 'users',
        entity_id: targetId == null ? null : String(targetId),
        before,
        after,
      },
    ]),
  }).catch(() => ({ response: null, body: null }))
}

async function activeAdminCount(
  excludeId: number,
  platformOnly = false,
): Promise<number> {
  const scope = platformOnly ? 'is_platform_admin=eq.true' : 'role=eq.admin'
  const { response, body } = await rest(
    `users?${scope}&is_active=eq.true&select=id&id=neq.${excludeId}`,
  )
  if (!response.ok || !Array.isArray(body)) {
    throw new Error('InternalError')
  }
  return body.length
}

async function profile(authUserId: string) {
  const { response, body } = await rest(
    `users?auth_user_id=eq.${authUserId}&select=id,username,display_name,role,is_active,is_platform_admin`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  return body[0]
}

// Membership rows are written with the service key: the Edge Function already
// verified the caller may assign that lot (assertCanAssignLot), and
// `set_lot_member` is platform-only and rejects the service role.
async function assignLot(userId: number, lotId: number, role: string) {
  const lot = parseLotId(lotId)
  const { response, body } = await rest(
    'lot_members?on_conflict=user_id,lot_id',
    {
      method: 'POST',
      headers: { Prefer: 'resolution=merge-duplicates,return=representation' },
      body: JSON.stringify([{ user_id: userId, lot_id: lot, role }]),
    },
  )
  if (!response.ok) {
    console.error('lot membership could not be written', body)
    throw new Error('LotNotFoundError')
  }
}

// The profile trigger seeds the default lot; a user created for another site
// must belong only to the requested one.
async function dropDefaultLot(userId: number) {
  const { response } = await rest(
    `lot_members?user_id=eq.${userId}&lot_id=eq.1`,
    { method: 'DELETE' },
  )
  if (!response.ok) throw new Error('InternalError')
}

// A role change applies to every membership of the target (the caller was
// checked to administer all of them, or is a platform admin).
async function setMembershipRole(userId: number, role: string) {
  const { response } = await rest(`lot_members?user_id=eq.${userId}`, {
    method: 'PATCH',
    body: JSON.stringify({ role }),
  })
  if (!response.ok) throw new Error('InternalError')
}

// Compensation: a half-created account (no lot) must not survive.
async function discardAccount(authUserId: string) {
  await auth(`admin/users/${authUserId}`, { method: 'DELETE' })
    .catch(() => null)
}

async function createUser(payload: Record<string, unknown>, caller: Caller) {
  const username = String(payload.username ?? '').trim().toLowerCase()
  const pin = String(payload.pin ?? '')
  const role = parseRole(payload.role, 'operator')
  const lotId = parseLotId(payload.lot_id)
  const displayName = String(payload.display_name ?? username)
  if (!/^[a-z0-9._-]+$/.test(username)) {
    throw new Error('InvalidUsername')
  }
  if (pin.length < 6) {
    throw new Error('InvalidPin')
  }
  assertCanAssignLot(caller.actor, lotId)

  const created = await auth('admin/users', {
    method: 'POST',
    body: JSON.stringify({
      email: `${username}@parking.local`,
      password: pin,
      email_confirm: true,
      app_metadata: { role },
      user_metadata: { display_name: displayName },
    }),
  })
  if (!created.response.ok) {
    const message = created.body?.msg ?? created.body?.message ?? 'User creation failed'
    throw new Error(message)
  }
  let createdProfile
  try {
    createdProfile = await profile(created.body.id)
    // Drop the seeded default lot BEFORE granting the requested one, so a
    // failure can never leave the new user inside lot 1.
    if (lotId !== 1) await dropDefaultLot(Number(createdProfile.id))
    await assignLot(Number(createdProfile.id), lotId, role)
  } catch (error) {
    await discardAccount(created.body.id)
    throw error
  }
  await auditUser(caller.id, 'insert', Number(createdProfile.id), null, {
    username: createdProfile.username,
    role,
    is_active: true,
    lot_id: lotId,
  })
  return createdProfile
}

async function resetPin(payload: Record<string, unknown>, caller: Caller) {
  const id = Number(payload.id)
  const pin = String(payload.pin ?? '')
  if (pin.length < 6) {
    throw new Error('InvalidPin')
  }
  const { response, body } = await rest(
    `users?id=eq.${id}&select=auth_user_id`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  assertCanChangeCredentials(caller.actor, await targetOf(id))
  const updated = await auth(`admin/users/${body[0].auth_user_id}`, {
    method: 'PUT',
    body: JSON.stringify({ password: pin }),
  })
  if (!updated.response.ok) {
    const message = updated.body?.msg ?? updated.body?.message ?? 'PIN reset failed'
    throw new Error(message)
  }
  await auditUser(caller.id, 'update', id, null, { pin_reset: true })
  return await profile(body[0].auth_user_id)
}

async function deleteUser(payload: Record<string, unknown>, caller: Caller) {
  assertPlatformAdmin(caller.actor)
  const id = Number(payload.id)
  const { response, body } = await rest(
    `users?id=eq.${id}&select=auth_user_id,username,role,is_active,is_platform_admin`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  const target = body[0]
  if (target.auth_user_id === caller.authId) {
    throw new Error('CannotDeleteSelfError')
  }
  await assertNotLastAdmin(id, target)
  const removed = await auth(`admin/users/${target.auth_user_id}`, {
    method: 'DELETE',
  })
  if (!removed.response.ok) {
    throw new Error('User delete failed')
  }
  await rest(`users?id=eq.${id}`, { method: 'DELETE' })
  await auditUser(caller.id, 'delete', id, {
    username: target.username,
    role: target.role,
    is_active: target.is_active,
  }, null)
  return { deleted: true }
}

// Never leave the installation without an active admin, nor without an
// active platform admin.
async function assertNotLastAdmin(
  id: number,
  target: { role: string; is_active: boolean; is_platform_admin?: boolean },
) {
  if (!target.is_active) return
  if (target.role === 'admin' && (await activeAdminCount(id)) === 0) {
    throw new Error('LastAdminError')
  }
  if (target.is_platform_admin && (await activeAdminCount(id, true)) === 0) {
    throw new Error('LastAdminError')
  }
}

async function updateUser(payload: Record<string, unknown>, caller: Caller) {
  const id = Number(payload.id)
  const { response, body } = await rest(
    `users?id=eq.${id}&select=auth_user_id,role,is_active,is_platform_admin`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  const authUserId = body[0].auth_user_id
  const newRole = payload.role == null ? null : parseRole(payload.role)
  const target = await targetOf(id)
  if (payload.pin != null) {
    // Same credential-reset path as reset_pin: same lot guard.
    assertCanChangeCredentials(caller.actor, target)
  }
  assertCanManageTarget(caller.actor, target)
  const demoting = newRole != null && newRole !== 'admin'
  const deactivating = payload.is_active === false
  const lotId = payload.lot_id == null ? null : parseLotId(payload.lot_id)
  if (lotId != null) assertCanAssignLot(caller.actor, lotId)
  if (demoting || deactivating) {
    await assertNotLastAdmin(id, {
      ...body[0],
      // Demoting a role never removes the platform flag (SQL-only).
      is_platform_admin: deactivating && body[0].is_platform_admin,
    })
  }

  const authPatch: Record<string, unknown> = {}
  if (payload.pin != null) authPatch.password = String(payload.pin)
  if (payload.is_active != null) {
    authPatch.ban_duration = payload.is_active ? 'none' : '876000h'
  }
  if (payload.role != null || payload.display_name != null) {
    const current = await auth(`admin/users/${authUserId}`)
    const appMetadata = { ...(current.body?.app_metadata ?? {}) }
    const userMetadata = { ...(current.body?.user_metadata ?? {}) }
    if (newRole != null) appMetadata.role = newRole
    if (payload.display_name != null) {
      userMetadata.display_name = payload.display_name
    }
    authPatch.app_metadata = appMetadata
    authPatch.user_metadata = userMetadata
  }
  if (Object.keys(authPatch).length > 0) {
    const updated = await auth(`admin/users/${authUserId}`, {
      method: 'PUT',
      body: JSON.stringify(authPatch),
    })
    if (!updated.response.ok) {
      const message = updated.body?.msg ?? updated.body?.message ?? 'User update failed'
      throw new Error(message)
    }
  }

  const localPatch: Record<string, unknown> = {}
  if (newRole != null) localPatch.role = newRole
  if (payload.is_active != null) localPatch.is_active = payload.is_active
  if (payload.display_name != null) localPatch.display_name = payload.display_name
  if (Object.keys(localPatch).length > 0) {
    await rest(`users?id=eq.${id}`, {
      method: 'PATCH',
      body: JSON.stringify(localPatch),
    })
  }
  if (newRole != null) await setMembershipRole(id, newRole)
  if (lotId != null) {
    const membershipRole = newRole ?? (body[0].role === 'admin' ? 'admin' : 'operator')
    await assignLot(id, lotId, membershipRole)
  }
  const changed: Record<string, unknown> = {}
  if (newRole != null) changed.role = newRole
  if (payload.is_active != null) changed.is_active = payload.is_active
  if (payload.display_name != null) changed.display_name = payload.display_name
  if (lotId != null) changed.lot_id = lotId
  if (Object.keys(changed).length > 0) {
    await auditUser(caller.id, 'update', id, null, changed)
  }
  return await profile(authUserId)
}

Deno.serve(async (req) => {
  const started = Date.now()
  let action = 'unknown'
  const cors = staffCorsHeaders(req, ALLOWED_ORIGINS, {
    allowHeaders: 'authorization, x-client-info, apikey, content-type',
  })
  // One structured line per request: greppable in `docker compose logs
  // functions` and free of user data.
  const done = (body: unknown, status = 200) => {
    console.log(
      JSON.stringify({
        fn: 'admin-users',
        action,
        status,
        ms: Date.now() - started,
        ok: status < 400,
      }),
    )
    return json(body, status, cors)
  }

  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: cors })
  }
  try {
    const caller = await requireAdmin(req)
    const payload = await req.json().catch(() => ({}))
    action = String(payload.action ?? 'unknown')
    switch (payload.action) {
      case 'create':
        return done(await createUser(payload, caller))
      case 'update':
        return done(await updateUser(payload, caller))
      case 'reset_pin':
        return done(await resetPin(payload, caller))
      case 'delete':
        return done(await deleteUser(payload, caller))
      default:
        return done({ message: 'Unknown action' }, 400)
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : 'InternalError'
    const status = message === 'AdminRequiredError' ||
        message === 'LotAccessDeniedError'
      ? 403
      : message === 'InvalidTokenError' || message === 'AuthenticationError'
      ? 401
      : message === 'LastAdminError' || message === 'CannotDeleteSelfError'
      ? 409
      : 400
    return done({ message }, status)
  }
})
