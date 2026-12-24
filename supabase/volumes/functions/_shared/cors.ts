// CORS allowlists of the Edge Functions.
//
// Staff functions: origins come from ALLOWED_ORIGINS (comma-separated). Unset
// keeps the legacy `*` and logs a warning once.
// Public checkout (payment-intent, pass-renewal-intent): `checkoutCors` below.
// Other public functions (booking, merchant portal, public evidence) keep `*`.

type CorsOptions = { allowHeaders: string; allowMethods?: string }

const baseHeaders = (options: CorsOptions): Record<string, string> => ({
  'Access-Control-Allow-Headers': options.allowHeaders,
  'Access-Control-Allow-Methods': options.allowMethods ?? 'POST, OPTIONS',
})

const splitList = (value: string) =>
  value.split(',').map((item) => item.trim()).filter(Boolean)

// Echoes the request origin only when it is listed.
function allowlistHeaders(
  origin: string,
  allowed: string[],
  options: CorsOptions,
): Record<string, string> {
  const headers = { ...baseHeaders(options), Vary: 'Origin' }
  return allowed.includes(origin)
    ? { ...headers, 'Access-Control-Allow-Origin': origin }
    : headers
}

let warned = false

export function staffCorsHeaders(
  req: Request,
  allowedOrigins: string,
  options: CorsOptions,
): Record<string, string> {
  const list = splitList(allowedOrigins)
  if (list.length === 0) {
    if (!warned) {
      warned = true
      console.warn('ALLOWED_ORIGINS is not set: staff CORS falls back to "*"')
    }
    return { ...baseHeaders(options), 'Access-Control-Allow-Origin': '*' }
  }
  return allowlistHeaders(req.headers.get('origin') ?? '', list, options)
}

// Every header the web client sends: the two `x-` ones at the end are set on
// the whole SupabaseClient (lib/app/di/injection.dart). A header missing here
// fails the preflight, and with it every payment from the browser.
const CHECKOUT_ALLOW_HEADERS =
  'authorization, x-client-info, apikey, content-type, x-lot-id, x-versioned-write'

const warnedEntries = new Set<string>()

function toWebOrigin(entry: string): string | null {
  try {
    const url = new URL(entry)
    if (url.protocol === 'https:' || url.protocol === 'http:') return url.origin
  } catch (_) {
    // Reported below.
  }
  if (!warnedEntries.has(entry)) {
    warnedEntries.add(entry)
    console.warn(`checkout CORS: ignoring invalid origin ${JSON.stringify(entry)}`)
  }
  return null
}

export type CheckoutCorsConfig = {
  // PUBLIC_ALLOWED_ORIGINS; blank means "the origin of redirectBase".
  allowedOrigins: string
  // PAYMENT_REDIRECT_BASE_URL, the public web app.
  redirectBase: string
}

export type CheckoutCors = {
  headers: Record<string, string>
  // The request names an origin that may not start payments: answer 403.
  refused: boolean
}

// Only the owner's web may start a payment from a browser. Requests without
// an Origin (native app, curl) pass: CORS is not authentication. A value that
// is set but has no valid origin fails closed.
//
// With both settings blank there is no redirect base, so the functions always
// answer 503 and no payment can start. Only then is the caller's origin echoed,
// so the page can read "payments not configured".
export function checkoutCors(req: Request, config: CheckoutCorsConfig): CheckoutCors {
  const origin = req.headers.get('origin') ?? ''
  const override = splitList(config.allowedOrigins)
  const base = config.redirectBase.trim()
  const sources = override.length > 0 ? override : base ? [base] : []
  const allowed = sources.length > 0
    ? sources.map(toWebOrigin).filter((item) => item !== null)
    : [origin].filter(Boolean)
  return {
    headers: allowlistHeaders(origin, allowed, { allowHeaders: CHECKOUT_ALLOW_HEADERS }),
    refused: origin !== '' && !allowed.includes(origin),
  }
}
