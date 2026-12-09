# OPS-05: Real smoke of `ENVOY_XFF_TRUSTED_HOPS` behind a proxy

Priority P3 | Size S | Depends on: a reverse proxy in front | Status: todo (manual)

## Goal
Verify the client IP seen by rate limits is the real one behind Caddy/nginx.

## Context
Envoy overwrites `X-Forwarded-For`; `ENVOY_XFF_TRUSTED_HOPS` (default 0; set 1
behind a proxy) controls how many hops are trusted (`.env.example`,
`supabase/volumes/api/envoy`, `docs/infrastructure.md`). Per-IP rate limits in
`public-evidence`, booking and device endpoints depend on it. Wrong value =
all users share the proxy IP (throttled together) or the IP is spoofable.

## Scope
Touch: docs (`docs/setup-cloud.md`, `docs/infrastructure.md`).

## Steps
1. With the proxy in front (see `supabase/volumes/proxy/caddy`), call a public
   endpoint from two different client IPs, with and without a forged
   `X-Forwarded-For: 1.2.3.4` header.
2. Check which IP the function logs/rate-limit key sees
   (`docker logs` of the function or Envoy access log).
3. Expected with `ENVOY_XFF_TRUSTED_HOPS=1`: real client IP; forged header
   ignored. With 0 behind a proxy: proxy IP.
4. Document the verified value and the check command.

## Acceptance criteria
- [ ] Forged header does not change the observed IP.
- [ ] Documented recipe.

## Tests to add
None (manual).

## Commands to verify
```bash
curl -s -H "X-Forwarded-For: 1.2.3.4" https://<host>/functions/v1/<public fn>
docker logs <envoy container> --tail 20
```

## Pitfalls
- Do not test against production traffic.
