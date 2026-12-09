// CORS for staff-only functions. Origins come from ALLOWED_ORIGINS
// (comma-separated). Unset keeps the legacy `*` and logs a warning once.
// Public functions (booking, merchant portal, public evidence) keep `*`.

let warned = false

export function staffCorsHeaders(
  req: Request,
  allowedOrigins: string,
  options: { allowHeaders: string; allowMethods?: string },
): Record<string, string> {
  const base: Record<string, string> = {
    'Access-Control-Allow-Headers': options.allowHeaders,
    'Access-Control-Allow-Methods': options.allowMethods ?? 'POST, OPTIONS',
  }
  const list = allowedOrigins.split(',').map((item) => item.trim()).filter(Boolean)
  if (list.length === 0) {
    if (!warned) {
      warned = true
      console.warn('ALLOWED_ORIGINS is not set: staff CORS falls back to "*"')
    }
    return { ...base, 'Access-Control-Allow-Origin': '*' }
  }
  const origin = req.headers.get('origin') ?? ''
  const headers = { ...base, Vary: 'Origin' }
  return list.includes(origin)
    ? { ...headers, 'Access-Control-Allow-Origin': origin }
    : headers
}
