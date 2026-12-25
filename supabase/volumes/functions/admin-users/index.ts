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
  newUserAuthPayload,
  parseLotId,
  parseRole,
  type Target,
} from './policy.ts'

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
const ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY')!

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

interface UserChange {
  role: string | null
  active: boolean | null
  displayName: string | null
  lotId: number | null
}

interface UserBefore {
  role: string
  is_active: boolean
  display_name: string
  members: { user_id: number; lot_id: number; role: string }[]
}

const RULES = ['LastAdminError', 'UserNotFoundError', 'LotNotFoundError', 'InvalidRoleError']

// Role, access and lots of a user in one transaction (0202). It refuses to
// leave a lot, or the installation, without an active admin; two requests at
// once wait for each other. A role applies to every membership of the user (the
// caller administers all of them, or is a platform admin).
async function applyChange(id: number, change: UserChange): Promise<UserBefore> {
  const { response, body } = await rest('rpc/admin_update_user', {
    method: 'POST',
    body: JSON.stringify({
      p_user_id: id,
      p_role: change.role,
      p_is_active: change.active,
      p_display_name: change.displayName,
      p_lot_id: change.lotId,
    }),
  })
  if (response.ok) return body as UserBefore
  if (RULES.includes(body?.message)) throw new Error(body.message)
  console.error('the user could not be changed', body)
  throw new Error('InternalError')
}

// Compensation: GoTrue refused after the change was stored. Putting admins back
// can never break the rule, so plain writes are enough.
async function undoChange(id: number, change: UserChange, before: UserBefore) {
  const writes: [string, RequestInit][] = [[`users?id=eq.${id}`, {
    method: 'PATCH',
    body: JSON.stringify({
      role: before.role,
      is_active: before.is_active,
      display_name: before.display_name,
    }),
  }]]
  if (before.members.length > 0) {
    writes.push(['lot_members?on_conflict=user_id,lot_id', {
      method: 'POST',
      headers: { Prefer: 'resolution=merge-duplicates,return=minimal' },
      body: JSON.stringify(before.members),
    }])
  }
  if (
    change.lotId != null &&
    !before.members.some((member) => member.lot_id === change.lotId)
  ) {
    writes.push([`lot_members?user_id=eq.${id}&lot_id=eq.${change.lotId}`, {
      method: 'DELETE',
    }])
  }
  for (const [path, init] of writes) {
    const undone = await rest(path, init).then((r) => r.response.ok, () => false)
    if (!undone) console.error(`user ${id} keeps a change that GoTrue refused`)
  }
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
    body: JSON.stringify(
      newUserAuthPayload({
        username,
        pin,
        role,
        lotId,
        displayName,
      }),
    ),
  })
  if (!created.response.ok) {
    const message = created.body?.msg ?? created.body?.message ?? 'User creation failed'
    throw new Error(message)
  }
  let createdProfile
  try {
    createdProfile = await profile(created.body.id)
    // The profile trigger already joined the requested lot
    // (`app_metadata.initial_lot_id`); this upsert keeps the role in sync and
    // covers a database that predates the migration.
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
  // The account loses its access first, under the last-admin rule.
  const change = { role: null, active: false, displayName: null, lotId: null }
  const before = await applyChange(id, change)
  await authOrUndo(id, change, before, 'User delete failed', () =>
    auth(`admin/users/${target.auth_user_id}`, { method: 'DELETE' }))
  await rest(`users?id=eq.${id}`, { method: 'DELETE' })
  await auditUser(caller.id, 'delete', id, {
    username: target.username,
    role: target.role,
    is_active: target.is_active,
  }, null)
  return { deleted: true }
}

// Runs a GoTrue call; when it says no, the stored change is put back. Without a
// clear answer (network, 5xx) the account may be deleted or changed: the change
// stays, so nobody gets access back by mistake, and the caller can repeat it.
async function authOrUndo(
  id: number,
  change: UserChange | null,
  before: UserBefore | null,
  fallback: string,
  call: () => ReturnType<typeof auth>,
) {
  const { response, body } = await call()
  if (response.ok) return
  if (response.status < 500 && change && before) await undoChange(id, change, before)
  throw new Error(body?.msg ?? body?.message ?? fallback)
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
  if (payload.is_active != null && typeof payload.is_active !== 'boolean') {
    throw new Error('InvalidDataError')
  }
  const lotId = payload.lot_id == null ? null : parseLotId(payload.lot_id)
  if (lotId != null) assertCanAssignLot(caller.actor, lotId)
  const change: UserChange = {
    role: newRole,
    active: payload.is_active ?? null,
    displayName: payload.display_name == null ? null : String(payload.display_name),
    lotId,
  }
  const before = Object.values(change).some((value) => value != null)
    ? await applyChange(id, change)
    : null

  const authPatch: Record<string, unknown> = {}
  if (payload.pin != null) authPatch.password = String(payload.pin)
  if (payload.is_active != null) {
    authPatch.ban_duration = payload.is_active ? 'none' : '876000h'
  }
  const updateAccount = async () => {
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
    return await auth(`admin/users/${authUserId}`, {
      method: 'PUT',
      body: JSON.stringify(authPatch),
    })
  }
  if (payload.pin != null || newRole != null || change.active != null || change.displayName != null) {
    await authOrUndo(id, change, before, 'User update failed', updateAccount)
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

export async function handle(req: Request): Promise<Response> {
  const started = Date.now()
  let action = 'unknown'
  const cors = staffCorsHeaders(req, Deno.env.get('ALLOWED_ORIGINS') ?? '')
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
}

if (import.meta.main) Deno.serve((req) => handle(req))
