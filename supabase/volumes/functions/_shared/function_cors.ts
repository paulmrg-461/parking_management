// CORS of the functions whose policy Envoy leaves to them (the
// `functions-v1-own-cors` route in volumes/api/envoy/lds.template.yaml).

import { checkoutCors, staffCorsHeaders } from './cors.ts'

type Env = (name: string) => string | undefined
type Policy = (req: Request, env: Env) => Record<string, string>

const checkout: Policy = (req, env) =>
  checkoutCors(req, {
    allowedOrigins: env('PUBLIC_ALLOWED_ORIGINS') ?? '',
    redirectBase: env('PAYMENT_REDIRECT_BASE_URL') ?? '',
  }).headers

const staff: Policy = (req, env) => staffCorsHeaders(req, env('ALLOWED_ORIGINS') ?? '')

const POLICIES = new Map<string, Policy>([
  ['payment-intent', checkout],
  ['pass-renewal-intent', checkout],
  ['admin-users', staff],
  ['report-assistant', staff],
])

export const OWN_CORS_FUNCTIONS = [...POLICIES.keys()]

// The router (`main`) answers for a function that never ran or that crashed:
// invalid JWT, boot error, timeout, uncaught exception. Without these headers
// the browser would report a connection error instead of, say, a 401. A
// response that already carries the policy is returned untouched.
export function withFunctionCors(
  req: Request,
  response: Response,
  env: Env = (name) => Deno.env.get(name),
): Response {
  const policy = POLICIES.get(new URL(req.url).pathname.split('/')[1])
  if (!policy || response.headers.has('Access-Control-Allow-Methods')) return response
  const headers = new Headers(response.headers)
  for (const [key, value] of Object.entries(policy(req, env))) headers.set(key, value)
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  })
}
