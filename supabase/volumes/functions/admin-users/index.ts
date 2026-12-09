// Admin-only user management on top of GoTrue.
//
// The service-role key never reaches the Flutter client: this function
// verifies the caller with their own JWT, checks the local profile role, and
// only then calls the GoTrue admin API.

import { staffCorsHeaders } from '../_shared/cors.ts'
import { assertSharesAdminLot, parseLotId, parseRole } from './policy.ts'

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

// Platform admin (users.role = 'admin') is not enough to touch another
// user's credentials: the caller must also administer a lot the target
// belongs to.
async function lotsOf(userId: number, adminOnly: boolean): Promise<number[]> {
  const roleFilter = adminOnly ? '&role=eq.admin' : ''
  const { response, body } = await rest(
    `lot_members?user_id=eq.${userId}${roleFilter}&select=lot_id`,
  )
  if (!response.ok || !Array.isArray(body)) throw new Error('InternalError')
  return body.map((row: { lot_id: unknown }) => Number(row.lot_id))
}

async function assertCallerAdministersTarget(
  actorId: number | null,
  targetId: number,
) {
  if (actorId == null) throw new Error('LotAccessDeniedError')
  assertSharesAdminLot(
    await lotsOf(actorId, true),
    await lotsOf(targetId, false),
  )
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

async function requireAdmin(req: Request): Promise<string> {
  const authId = await callerId(req)
  const { response, body } = await rest(
    `users?auth_user_id=eq.${authId}&select=role,is_active`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('InvalidTokenError')
  }
  if (!body[0].is_active) {
    throw new Error('InvalidTokenError')
  }
  if (body[0].role !== 'admin') {
    throw new Error('AdminRequiredError')
  }
  return authId
}

// The public.users trigger does not cover service-role writes, so user actions
// are audited here with the admin who performed them.
async function profileId(authUserId: string): Promise<number | null> {
  const { response, body } = await rest(
    `users?auth_user_id=eq.${authUserId}&select=id`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) return null
  return Number(body[0].id)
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

async function activeAdminCount(excludeId?: number): Promise<number> {
  const filter = excludeId == null ? '' : `&id=neq.${excludeId}`
  const { response, body } = await rest(
    `users?role=eq.admin&is_active=eq.true&select=id${filter}`,
  )
  if (!response.ok || !Array.isArray(body)) {
    throw new Error('InternalError')
  }
  return body.length
}

async function profile(authUserId: string) {
  const { response, body } = await rest(
    `users?auth_user_id=eq.${authUserId}&select=id,username,display_name,role,is_active`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  return body[0]
}

// Membership rows are written with the service key: the Edge Function already
// verified the caller is a platform admin, and `set_lot_member` would reject
// the service role (no auth.uid()).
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

async function createUser(payload: Record<string, unknown>, actorId: number | null) {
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
  const createdProfile = await profile(created.body.id)
  await assignLot(Number(createdProfile.id), lotId, role)
  await auditUser(actorId, 'insert', Number(createdProfile.id), null, {
    username: createdProfile.username,
    role,
    is_active: true,
    lot_id: lotId,
  })
  // The profile trigger seeds the default lot; a user created for another site
  // belongs only to the requested one.
  if (lotId !== 1) {
    await rest(`lot_members?user_id=eq.${createdProfile.id}&lot_id=eq.1`, {
      method: 'DELETE',
    })
  }
  return createdProfile
}

async function resetPin(payload: Record<string, unknown>, actorId: number | null) {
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
  await assertCallerAdministersTarget(actorId, id)
  const updated = await auth(`admin/users/${body[0].auth_user_id}`, {
    method: 'PUT',
    body: JSON.stringify({ password: pin }),
  })
  if (!updated.response.ok) {
    const message = updated.body?.msg ?? updated.body?.message ?? 'PIN reset failed'
    throw new Error(message)
  }
  await auditUser(actorId, 'update', id, null, { pin_reset: true })
  return await profile(body[0].auth_user_id)
}

async function deleteUser(
  payload: Record<string, unknown>,
  callerAuthId: string,
  actorId: number | null,
) {
  const id = Number(payload.id)
  const { response, body } = await rest(
    `users?id=eq.${id}&select=auth_user_id,username,role,is_active`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  const target = body[0]
  if (target.auth_user_id === callerAuthId) {
    throw new Error('CannotDeleteSelfError')
  }
  if (target.role === 'admin' && target.is_active) {
    if ((await activeAdminCount(id)) === 0) {
      throw new Error('LastAdminError')
    }
  }
  const removed = await auth(`admin/users/${target.auth_user_id}`, {
    method: 'DELETE',
  })
  if (!removed.response.ok) {
    throw new Error('User delete failed')
  }
  await rest(`users?id=eq.${id}`, { method: 'DELETE' })
  await auditUser(actorId, 'delete', id, {
    username: target.username,
    role: target.role,
    is_active: target.is_active,
  }, null)
  return { deleted: true }
}

async function updateUser(payload: Record<string, unknown>, actorId: number | null) {
  const id = Number(payload.id)
  const { response, body } = await rest(
    `users?id=eq.${id}&select=auth_user_id,role,is_active`,
  )
  if (!response.ok || !Array.isArray(body) || body.length === 0) {
    throw new Error('UserNotFoundError')
  }
  const authUserId = body[0].auth_user_id
  const newRole = payload.role == null ? null : parseRole(payload.role)
  if (payload.pin != null) {
    // Same credential-reset path as reset_pin: same lot guard.
    await assertCallerAdministersTarget(actorId, id)
  }
  const targetIsAdmin = body[0].role === 'admin' && body[0].is_active
  const demoting = newRole != null && newRole !== 'admin'
  const deactivating = payload.is_active === false
  const lotId = payload.lot_id == null ? null : parseLotId(payload.lot_id)
  if (targetIsAdmin && (demoting || deactivating)) {
    if ((await activeAdminCount(id)) === 0) {
      throw new Error('LastAdminError')
    }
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
    await auditUser(actorId, 'update', id, null, changed)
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
    const callerAuthId = await requireAdmin(req)
    const actorId = await profileId(callerAuthId)
    const payload = await req.json().catch(() => ({}))
    action = String(payload.action ?? 'unknown')
    switch (payload.action) {
      case 'create':
        return done(await createUser(payload, actorId))
      case 'update':
        return done(await updateUser(payload, actorId))
      case 'reset_pin':
        return done(await resetPin(payload, actorId))
      case 'delete':
        return done(await deleteUser(payload, callerAuthId, actorId))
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
