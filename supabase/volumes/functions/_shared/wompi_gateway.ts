// Wompi adapter. Every assumed detail of the provider API lives here, marked
// `ASSUMPTION`, so a change in their contract never reaches SQL or Flutter.
// Env is read on every call (not at import time) so the function can start
// before the secrets exist and the tests can stub them.

import type {
  CheckoutRequest,
  CheckoutSession,
  GatewayEvent,
  GatewayStatus,
  PaymentGateway,
  VerifiedEvent,
} from './payment_gateway.ts'

// ASSUMPTION: confirm with the Wompi docs before go-live.
const DEFAULT_SANDBOX_API = 'https://sandbox.wompi.co/v1'
const DEFAULT_PRODUCTION_API = 'https://production.wompi.co/v1'
const DEFAULT_CHECKOUT_URL = 'https://checkout.wompi.co/p/'
// SHA-256(reference + amount_in_cents + currency + expiration-time + integrity
// secret). The expiry is optional for Wompi, but once sent it must be signed, in
// this place and with the same text:
// https://docs.wompi.co/docs/colombia/widget-checkout-web/ (step 3).
const CHECKOUT_SIGNATURE_ORDER = [
  'reference',
  'amountInCents',
  'currency',
  'expirationTime',
] as const

const env = (name: string): string => Deno.env.get(name) ?? ''

const apiUrl = (): string =>
  env('WOMPI_API_URL') ||
  (env('WOMPI_ENV') === 'production' ? DEFAULT_PRODUCTION_API : DEFAULT_SANDBOX_API)

const checkoutBase = (): string => env('WOMPI_CHECKOUT_URL') || DEFAULT_CHECKOUT_URL

async function sha256Hex(input: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    'SHA-256',
    new TextEncoder().encode(input),
  )
  return [...new Uint8Array(digest)]
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('')
}

// Constant-time comparison: a timing oracle on the checksum is a forgery tool.
export function safeEqual(left: string, right: string): boolean {
  if (left.length !== right.length) return false
  let diff = 0
  for (let index = 0; index < left.length; index += 1) {
    diff |= left.charCodeAt(index) ^ right.charCodeAt(index)
  }
  return diff === 0
}

// Wompi joins the signed values with no separator and names them in the
// (unauthenticated) body, so whoever holds one signed event can re-split the
// same characters into other values and keep the checksum. Two rules follow:
//   * these three must always be signed, or the event is refused;
//   * an event is proof by itself only when it is exactly the documented
//     default list and `isUnambiguous`; any other one is a hint to look up.
// https://docs.wompi.co/docs/colombia/eventos/ (section "Seguridad").
const DEFAULT_SIGNED_PROPERTIES = [
  'transaction.id',
  'transaction.status',
  'transaction.amount_in_cents',
] as const

// Clock difference allowed for an event that is trusted by its signature, and
// for any event dated in the future.
const DIRECT_EVENT_WINDOW_SECONDS = 10 * 60

// Oldest event accepted as a hint. Wompi retries 30 minutes, 3 hours and 24
// hours later (27.5 h if the delays add up) and does not document whether a
// retry carries a new timestamp: https://docs.wompi.co/docs/colombia/eventos/
const MAX_EVENT_AGE_SECONDS = 48 * 60 * 60

const LOOKUP_TIMEOUT_MS = 8_000

const KNOWN_STATUSES: readonly string[] = [
  'APPROVED',
  'DECLINED',
  'VOIDED',
  'ERROR',
  'PENDING',
]

function hasRequiredProperties(properties: unknown[]): boolean {
  const names = new Set(properties.map(String))
  return DEFAULT_SIGNED_PROPERTIES.every((name) => names.has(name))
}

function isDefaultList(properties: unknown[]): boolean {
  return properties.length === DEFAULT_SIGNED_PROPERTIES.length &&
    DEFAULT_SIGNED_PROPERTIES.every((name, index) => properties[index] === name)
}

// `<id><status><amount><timestamp>` has a single reading under these rules:
//   * amount and timestamp are JSON integers, so `String()` gives no leading
//     zero, sign or exponent, and a timestamp inside the direct window always
//     has the same number of digits: the border between the two is fixed;
//   * the status is exactly a known word. The digits end where its last letter
//     is and no known word is the ending of another one, so the border between
//     the id and the status is fixed too.
function isUnambiguous(
  transaction: Record<string, unknown>,
  timestamp: unknown,
): boolean {
  const amount = transaction.amount_in_cents
  return typeof transaction.id === 'string' && transaction.id !== '' &&
    KNOWN_STATUSES.includes(transaction.status as string) &&
    Number.isSafeInteger(amount) && (amount as number) > 0 &&
    Number.isSafeInteger(timestamp)
}

/** Seconds since the event was signed; negative in the future. */
function ageSeconds(timestamp: unknown): number {
  const isNumeric = typeof timestamp === 'number' || typeof timestamp === 'string'
  return isNumeric ? Date.now() / 1000 - Number(timestamp) : NaN
}

// `properties` are dot paths relative to the payload's `data` object.
function propertyAt(source: unknown, path: string): string {
  let current: unknown = source
  for (const part of path.split('.')) {
    if (current === null || typeof current !== 'object') return ''
    current = (current as Record<string, unknown>)[part]
  }
  return current === null || current === undefined ? '' : String(current)
}

function statusOf(value: unknown): GatewayStatus {
  const status = String(value ?? '').toUpperCase() as GatewayStatus
  return KNOWN_STATUSES.includes(status) ? status : 'ERROR'
}

function mapTransaction(transaction: Record<string, unknown>): GatewayEvent {
  const cents = Number(transaction.amount_in_cents)
  return {
    transactionId: String(transaction.id ?? ''),
    reference: String(transaction.reference ?? ''),
    status: statusOf(transaction.status),
    // ASSUMPTION: COP has no minor-unit decimals in the app; a value that is
    // not divisible by 100 becomes -1 so the RPC records a mismatch instead of
    // silently rounding money.
    amount: Number.isFinite(cents) && cents % 100 === 0 ? cents / 100 : -1,
    currency: String(transaction.currency ?? ''),
    method: String(
      transaction.payment_method_type ??
        (transaction.payment_method as { type?: unknown } | undefined)?.type ??
        '',
    ),
    occurredAt: String(
      transaction.finalized_at ?? transaction.created_at ?? '',
    ),
    raw: transaction,
  }
}

export class WompiGateway implements PaymentGateway {
  readonly name = 'wompi'

  isConfigured(): boolean {
    return env('WOMPI_PUBLIC_KEY') !== '' &&
      env('WOMPI_PRIVATE_KEY') !== '' &&
      env('WOMPI_INTEGRITY_SECRET') !== '' &&
      env('WOMPI_EVENTS_SECRET') !== ''
  }

  async createCheckout(input: CheckoutRequest): Promise<CheckoutSession> {
    const publicKey = env('WOMPI_PUBLIC_KEY')
    const integrity = env('WOMPI_INTEGRITY_SECRET')
    if (!publicKey || !integrity) {
      throw new Error('PaymentsNotConfiguredError')
    }
    // ASSUMPTION: `amount_in_cents` is the major unit x 100 (COP pesos).
    const amountInCents = Math.round(input.amount * 100)
    // Wompi's example is `2023-06-09T20:28:50.000Z`; PostgreSQL sends an offset
    // and microseconds. An unreadable date throws: no link without an expiry.
    const expirationTime = new Date(input.expiresAt).toISOString()
    const values: Record<string, string | number> = {
      reference: input.reference,
      amountInCents,
      currency: input.currency,
      expirationTime,
    }
    const signature = await sha256Hex(
      CHECKOUT_SIGNATURE_ORDER.map((key) => String(values[key])).join('') +
        integrity,
    )

    const url = new URL(checkoutBase())
    url.searchParams.set('public-key', publicKey)
    url.searchParams.set('currency', input.currency)
    url.searchParams.set('amount-in-cents', String(amountInCents))
    url.searchParams.set('reference', input.reference)
    url.searchParams.set('redirect-url', input.redirectUrl)
    url.searchParams.set('signature:integrity', signature)
    // The price is frozen in the intent, so the link ends with it. It limits
    // when a payment can start; one that is confirmed later is still credited.
    url.searchParams.set('expiration-time', expirationTime)
    return { checkoutUrl: url.toString() }
  }

  async verifyEvent(
    rawBody: string,
    headers: Headers,
  ): Promise<VerifiedEvent | null> {
    const secret = env('WOMPI_EVENTS_SECRET')
    if (!secret) return null

    let body: Record<string, unknown> | null = null
    try {
      body = JSON.parse(rawBody) as Record<string, unknown>
    } catch (_) {
      return null
    }
    const signature = body?.signature as
      | { properties?: unknown; checksum?: unknown }
      | undefined
    if (
      !signature || !Array.isArray(signature.properties) ||
      typeof signature.checksum !== 'string'
    ) {
      return null
    }
    const timestamp = body?.timestamp
    const age = ageSeconds(timestamp)
    if (!(age <= MAX_EVENT_AGE_SECONDS && age >= -DIRECT_EVENT_WINDOW_SECONDS)) {
      return null
    }
    if (!hasRequiredProperties(signature.properties)) return null

    // checksum = SHA-256(concat(properties, in order) + timestamp + events
    // secret), hex encoded: https://docs.wompi.co/docs/colombia/eventos/
    const concatenated = signature.properties
      .map((path) => propertyAt(body?.data, String(path)))
      .join('')
    const expected = await sha256Hex(`${concatenated}${timestamp}${secret}`)
    const received = signature.checksum.toLowerCase()
    if (!safeEqual(expected, received)) return null

    const headerChecksum = headers.get('X-Event-Checksum')
    if (headerChecksum && !safeEqual(headerChecksum.toLowerCase(), received)) {
      return null
    }

    const transaction = (body?.data as { transaction?: unknown } | undefined)
      ?.transaction
    if (!transaction || typeof transaction !== 'object') return null
    const source = transaction as Record<string, unknown>
    return {
      ...mapTransaction({
        ...source,
        // The documented event has no `finalized_at`: its own time is closest.
        finalized_at: source.finalized_at ??
          new Date(Number(timestamp) * 1000).toISOString(),
      }),
      raw: source,
      trusted: age <= DIRECT_EVENT_WINDOW_SECONDS &&
        isDefaultList(signature.properties) &&
        isUnambiguous(source, timestamp),
    }
  }

  // GET /v1/transactions/{id}, private key only; an unknown id answers 404:
  // https://docs.wompi.co/docs/colombia/seguimiento-de-transacciones/
  // https://docs.wompi.co/docs/colombia/errores/
  async findTransaction(transactionId: string): Promise<GatewayEvent | null> {
    // The id comes from the event: keep it inside its path segment.
    if (!/^[A-Za-z0-9_-]{1,64}$/.test(transactionId)) return null
    const response = await this.#get(`/transactions/${transactionId}`)
    if (response.status === 404) {
      await response.body?.cancel()
      return null
    }
    const data = (await this.#json(response))?.data
    if (!data || typeof data !== 'object' || Array.isArray(data)) {
      throw new Error('PaymentLookupError')
    }
    return mapTransaction(data as Record<string, unknown>)
  }

  // GET /v1/transactions?reference=, private key only (Wompi OpenAPI 1.2.0,
  // https://app.swaggerhub.com/apis-docs/waybox/wompi/1.2.0). Several rows can
  // share a reference: the checkout lets the customer retry a failed payment,
  // https://docs.wompi.co/docs/colombia/reintento-de-pago/
  async findByReference(reference: string): Promise<GatewayEvent[]> {
    const query = new URLSearchParams({ reference })
    const response = await this.#get(`/transactions?${query}`)
    const data = (await this.#json(response))?.data
    if (!Array.isArray(data)) throw new Error('PaymentLookupError')
    return data
      .filter((row): row is Record<string, unknown> =>
        row !== null && typeof row === 'object'
      )
      .map(mapTransaction)
  }

  #get(path: string): Promise<Response> {
    const privateKey = env('WOMPI_PRIVATE_KEY')
    // With a public key Wompi answers 404, which would read as "unknown".
    if (!privateKey.startsWith('prv_')) {
      return Promise.reject(new Error('PaymentsNotConfiguredError'))
    }
    return fetch(`${apiUrl()}${path}`, {
      headers: { Authorization: `Bearer ${privateKey}` },
      signal: AbortSignal.timeout(LOOKUP_TIMEOUT_MS),
    })
  }

  async #json(response: Response): Promise<{ data?: unknown } | null> {
    if (!response.ok) {
      await response.body?.cancel()
      throw new Error('PaymentLookupError')
    }
    return await response.json() as { data?: unknown } | null
  }
}
