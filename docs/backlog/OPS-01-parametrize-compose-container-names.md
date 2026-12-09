# OPS-01: Parametrize compose container names so a second stack can run

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
A second copy of the stack (for e2e) can run beside the dev stack without
name clashes, and `supabase/tests/e2e.sh` can target it.

## Context
`supabase/docker-compose.yml` has 11 hard-coded `container_name:` entries
(`supabase-studio`, `supabase-envoy`, `supabase-auth`, `supabase-rest`, ...,
`supabase-db`). Two stacks cannot coexist, and an e2e run recreates the live
dev containers. The root `docker-compose.yml` includes it (line ~7
`include: - path: supabase/docker-compose.yml`). `supabase/tests/e2e.sh`
itself is curl-only against `SUPABASE_URL` (no container names), so the fix is
in compose, host ports and docs. CI (`.github/workflows/ci.yml` job
`supabase-e2e`) uses `docker compose up -d`.

## Scope
Touch: `supabase/docker-compose.yml`, `docker-compose.yml`, `.env.example`,
`docs/infrastructure.md`, `docs/setup-local.md`, `docs/agent-memory.md`.
Out of scope: changing service names or networks used by Envoy config.

## Steps
1. List what other files reference container names:
   `grep -rn "supabase-db\|supabase-auth\|supabase-rest\|supabase-envoy" --include=*.sh --include=*.yml --include=*.yaml --include=*.md --include=*.conf . | grep -v openspec`.
2. Replace each `container_name: supabase-X` with
   `container_name: ${COMPOSE_PROJECT_NAME:-supabase}-X` (default keeps today's
   names, so nothing changes for the dev stack). Alternative: delete
   `container_name` and rely on compose project naming; only do that if no
   script depends on the fixed names.
3. Make host ports overridable (`${KONG_HTTP_PORT:-8000}` style; check which
   ports compose publishes: `grep -n "ports:" -A3 supabase/docker-compose.yml`).
4. Verify with `docker compose config` (no start needed):
   `COMPOSE_PROJECT_NAME=e2e docker compose config | grep container_name`.
5. Document "second stack" recipe in `docs/setup-local.md`:
   `COMPOSE_PROJECT_NAME=e2e SUPABASE_PUBLIC_URL=http://localhost:18000 ...`.
6. Do NOT start or recreate the dev stack as part of testing; use
   `docker compose config` only (or ask the human).

## Acceptance criteria
- [ ] Default config output identical for the dev stack (diff of
      `docker compose config` before/after, ignoring ordering).
- [ ] With `COMPOSE_PROJECT_NAME=e2e` all container names/ports differ.

## Tests to add
None automated; CI `supabase-config` job (`docker compose config`) must pass.

## Commands to verify
```bash
docker compose config > /tmp/before.yml   # before your change
docker compose config > /tmp/after.yml    # after
COMPOSE_PROJECT_NAME=e2e docker compose config | grep -E "container_name|published"
```

## Pitfalls
- Never run `docker compose down`/`up` against the dev stack.
- Envoy/Caddy config may refer to upstream container names: grep
  `supabase/volumes/api/envoy` before renaming.
