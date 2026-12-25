// Reconciliation job: a lost webhook must not leave a paid customer unpaid.
// Service-role only (the job posts with the service key); it asks the gateway
// for every unpaid intent of the last 24 hours that is older than 10 minutes
// (pending, expired, declined or error) and feeds the answer through
// the same `apply_payment_event`, so the idempotency lives in one place.

import type { GatewayEvent, PaymentGateway } from '../_shared/payment_gateway.ts'
import {
  errorName,
  json,
  logLine,
  type RpcResult,
  serviceRpc,
} from '../_shared/http.ts'
import { WompiGateway } from '../_shared/wompi_gateway.ts'

export type ReconcileDeps = {
  gateway: PaymentGateway
  serviceKey: () => string
  rpc: (name: string, params: Record<string, unknown>) => Promise<RpcResult>
}

function defaultDeps(): ReconcileDeps {
  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? ''
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  return {
    gateway: new WompiGateway(),
    serviceKey: () => serviceKey,
    rpc: (name, params) => serviceRpc(supabaseUrl, serviceKey, name, params),
  }
}

type PendingIntent = { id: number; reference: string; gateway: string; amount: number }

// The customer can retry a failed payment with the same reference, so several
// attempts come back. The approved one decides; a failed one says nothing while
// another attempt is approved or still running.
export function decisiveEvents(
  events: GatewayEvent[],
  reference: string,
): GatewayEvent[] {
  const own = events.filter((event) => event.reference === reference)
  const isOpen = own.some((event) =>
    event.status === 'APPROVED' || event.status === 'PENDING'
  )
  return own
    .filter((event) =>
      event.status !== 'PENDING' &&
      !(isOpen && (event.status === 'DECLINED' || event.status === 'ERROR'))
    )
    .sort((a, b) =>
      Number(b.status === 'APPROVED') - Number(a.status === 'APPROVED')
    )
}

export async function handle(
  req: Request,
  deps: ReconcileDeps = defaultDeps(),
): Promise<Response> {
  const startedAt = Date.now()
  const done = (body: Record<string, unknown>, status = 200) => {
    logLine('payments-reconcile', startedAt, status, body)
    return json(body, status)
  }

  const authorization = req.headers.get('Authorization') ?? ''
  if (deps.serviceKey() === '' || authorization !== `Bearer ${deps.serviceKey()}`) {
    return done({ message: 'Forbidden' }, 403)
  }
  if (!deps.gateway.isConfigured()) {
    return done({ configured: false, checked: 0 })
  }

  const listed = await deps.rpc('list_reconcilable_payment_intents', {
    p_older_than_minutes: 10,
  })
  if (!listed.ok) {
    const name = errorName(listed.body)
    console.error(JSON.stringify({
      fn: 'payments-reconcile',
      rpc: 'list_reconcilable_payment_intents',
      status: listed.status,
      error: name,
    }))
    return done({ configured: true, checked: 0, applied: 0 }, 500)
  }

  const intents = Array.isArray(listed.body) ? listed.body as PendingIntent[] : []
  let applied = 0
  let failed = 0
  for (const intent of intents) {
    let events: GatewayEvent[] = []
    try {
      events = await deps.gateway.findByReference(intent.reference)
    } catch (_) {
      failed += 1
      continue
    }
    for (const event of decisiveEvents(events, intent.reference)) {
      const result = await deps.rpc('apply_payment_event', {
        p_gateway: deps.gateway.name,
        p_event: {
          transaction_id: event.transactionId,
          reference: event.reference,
          status: event.status,
          amount: event.amount,
          currency: event.currency,
          method: event.method,
          occurred_at: event.occurredAt,
          raw: event.raw,
        },
      })
      if (result.ok) {
        const body = result.body as { applied?: boolean }
        if (body.applied === true) applied += 1
      }
    }
  }

  return done({ configured: true, checked: intents.length, applied, failed })
}

if (import.meta.main) Deno.serve((req) => handle(req))
