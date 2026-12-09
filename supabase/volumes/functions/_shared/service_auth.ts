import { safeEqual } from './wompi_gateway.ts'

// Service-key gate for cron-style functions. Returns the HTTP status to
// answer with, or null when the caller presented the service key.
// 503 when the key is not configured: comparing against the literal
// `Bearer undefined` / `Bearer ` would otherwise authenticate anybody.
export function checkServiceKey(req: Request, serviceKey: string): 403 | 503 | null {
  if (!serviceKey) return 503
  const presented = req.headers.get('authorization') ?? ''
  return safeEqual(presented, `Bearer ${serviceKey}`) ? null : 403
}
