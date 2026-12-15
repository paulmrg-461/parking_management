// Token-bucket rate limiter keyed by caller (e.g. client IP).
//
// State lives in the memory of one Edge Runtime instance: with several
// instances/workers each one counts on its own, so the effective limit is
// `capacity` per instance. It is a cheap brake against scraping/guessing, not
// a global quota; a gateway-level limit is the real backstop.

export type RateLimiterOptions = {
  /** Burst size: requests allowed back to back. */
  capacity: number
  /** Tokens regained per second. */
  refillPerSecond: number
  /** Keys kept in memory; the oldest is dropped beyond this. */
  maxKeys?: number
  now?: () => number
}

export type RateLimiter = {
  /** True when the request may proceed; consumes one token. */
  allow(key: string): boolean
}

type Bucket = { tokens: number; updated: number }

export function createRateLimiter(options: RateLimiterOptions): RateLimiter {
  const { capacity, refillPerSecond, maxKeys = 10_000 } = options
  const now = options.now ?? Date.now
  const buckets = new Map<string, Bucket>()

  return {
    allow(key: string): boolean {
      const t = now()
      const bucket = buckets.get(key) ?? { tokens: capacity, updated: t }
      const elapsed = Math.max(0, t - bucket.updated) / 1000
      bucket.tokens = Math.min(capacity, bucket.tokens + elapsed * refillPerSecond)
      bucket.updated = t
      // Re-insert so Map order tracks recency for eviction.
      buckets.delete(key)
      buckets.set(key, bucket)
      if (buckets.size > maxKeys) {
        const oldest = buckets.keys().next().value
        if (oldest !== undefined) buckets.delete(oldest)
      }
      if (bucket.tokens < 1) return false
      bucket.tokens -= 1
      return true
    },
  }
}

/** Best-effort client IP from proxy headers; 'unknown' when absent. */
export function clientIp(headers: Headers): string {
  const forwarded = headers.get('x-forwarded-for')?.split(',')[0]?.trim()
  return forwarded || headers.get('x-real-ip')?.trim() || 'unknown'
}
