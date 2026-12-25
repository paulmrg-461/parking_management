# Documentation

Operational and technical documentation for the parking management system.
Start here, then open the page you need.

| Document | What it answers |
|---|---|
| [`project-overview.md`](project-overview.md) | **Executive summary**: what the system does, module status, verified quality and intentional limitations. |
| [`environment-guide.en.md`](environment-guide.en.md) | **Onboarding guide (English)**: Docker, Supabase, mobile and web, optional integrations, what is free and what costs money. |
| [`environment-guide.md`](environment-guide.md) | The same onboarding guide in Spanish. |
| [`setup-local.md`](setup-local.md) | How to run the whole stack on a laptop from zero (Docker + Flutter + admin user + tests). |
| [`setup-cloud.md`](setup-cloud.md) | How to put it in production on a VM with a domain, HTTPS, backups and push credentials. |
| [`architecture.md`](architecture.md) | How the system is put together: components, Flutter layers, and the flows for check-in, billing, shifts, notifications and multi-site. |
| [`infrastructure.md`](infrastructure.md) | Services, ports, volumes, environment variables, operations (logs, health, backup/restore, cron, scaling). |
| [`database.md`](database.md) | Tables, relationships (ER diagram), RPC catalog, RLS model and migration rules. |
| [`barrier-control.md`](barrier-control.md) | **Barriers**: who may open one, signed commands, the operator page, firmware contract, retention and rollback. |
| [`lpr-gate.md`](lpr-gate.md) | **Plate camera**: decision table, operator inbox, settings, device protocol, retention and rollback. |
| [`bay-sensors.md`](bay-sensors.md) | **Bay sensors**: effective state, health, discrepancies, hub protocol, calibration, wiring and pilot. |
| [`device-gateway.md`](device-gateway.md) | **Device protocol**: headers, endpoints, error table, retry/sequence rules, key rotation and the automated smoke. |
| [`slot-board.md`](slot-board.md) | **Slot board**: the live bay grid, its states and the operator actions. |
| [`ui-kit.md`](ui-kit.md) | **Design system**: four screen states, shared widgets, tokens, accessibility and per-module conventions. |
| [`production-readiness.md`](production-readiness.md) | **Go-live checklist**: SLOs, infrastructure, data/schema guards, security, resilience, observability and the release checklist. |
| [`runbook-deploy.md`](runbook-deploy.md) | **Deploy**: preflight, steps in order, measured downtime, how to check and how to go back. |
| [`operations-systemd.md`](operations-systemd.md) | Host timers for the healthcheck, notifications cron and nightly backups (retention/offsite). |
| [`runbook-restore.md`](runbook-restore.md) | Backup contents, monthly restore drill, production restore and verification checklist. |
| [`runbook-secrets.md`](runbook-secrets.md) | Secret inventory, quarterly review, PIN/JWT/DB rotation procedures and leak response. |
| [`backlog/`](backlog/README.md) | **Pending tasks**: prioritized, self-contained task files (architecture, UI kit, security, ops, edge) with exact verify commands. |
| [`agent-memory.md`](agent-memory.md) | Current state, invariants and gotchas for whoever (human or agent) picks the work up next. |
| [`../QUICKSTART.md`](../QUICKSTART.md) | One page, commands only: stack up, admin user, run web/Android, verify. |
| [`../CHANGELOG.md`](../CHANGELOG.md) | Notable added/changed/fixed/security items and the migration history. |

For product decisions and the delivered/planned roadmap see
[`../PROGRESS.md`](../PROGRESS.md); for coding rules see
[`../AGENTS.md`](../AGENTS.md); for specs see [`../openspec/`](../openspec).

## Diagram conventions

All diagrams are Mermaid inside Markdown, so GitHub renders them and they stay
reviewable in a diff. They are the source of truth for the shape of the system:
edit the diagram with the code change instead of adding a picture elsewhere.

```mermaid
flowchart LR
  user[Operator / admin] --> app[Flutter app<br/>Android + Web]
  app -->|HTTPS| gw[Envoy gateway]
  gw --> auth[GoTrue]
  gw --> rest[PostgREST]
  gw --> storage[Storage]
  gw --> realtime[Realtime]
  gw --> fn[Edge Functions]
  rest --> db[(PostgreSQL 17)]
  auth --> db
  storage --> db
  realtime --> db
  fn --> db
```

## Keeping these docs true

- New table → update `database.md` (diagram + table list) in the same PR.
- New service, port or volume → update `infrastructure.md`.
- New cross-cutting flow (e.g. a payment provider) → update `architecture.md`.
- New setup step or required secret → update `setup-local.md` **and**
  `setup-cloud.md`; secrets go in `.env.example` with a safe default.

## Archive

Dated history: [`archive/agent-memory-2026.md`](archive/agent-memory-2026.md) and [`archive/CHANGELOG-2026-11-and-earlier.md`](archive/CHANGELOG-2026-11-and-earlier.md).
