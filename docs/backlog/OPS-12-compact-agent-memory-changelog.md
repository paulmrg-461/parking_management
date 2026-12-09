# OPS-12: Compact `docs/agent-memory.md` and `CHANGELOG.md`

Priority P2 | Size M | Depends on: none (do it when no other agent is editing them) | Status: todo

## Goal
`docs/agent-memory.md` (2913 lines; meant to be short) is a current-state
page under ~400 lines; the history moves to the changelog/archive; the
changelog stays readable.

## Context
`docs/agent-memory.md` begins with "Keep it short and current: append
decisions and gotchas, delete what the code now explains" but holds dated
batches ("Hardening batch (2026-12-09)", "(2026-11-18)", ...). `CHANGELOG.md`
is 1763 lines. Both are read at the start of every agent session, so size
costs tokens and causes errors.

## Scope
Touch: `docs/agent-memory.md`, new `docs/archive/agent-memory-2026.md`,
`CHANGELOG.md` (only structure), `docs/README.md` index line. Out of scope:
deleting facts that are still true.

## Steps
1. Copy the current file to `docs/archive/agent-memory-2026.md` (keep the
   full history; archive, never delete).
2. In `docs/agent-memory.md` keep ONLY: stack summary, current test/coverage
   numbers, invariants (RLS, idempotency, roles, 0149 grants, money), run
   commands, known gotchas still true, open items. For each dated batch decide
   "still true and not obvious from code" (keep one line) or "history" (leave
   in the archive).
3. Verify every fact you keep against the code with grep before keeping it
   (migration numbers, command names).
4. CHANGELOG: group old entries by month under collapsible headings or move
   entries older than 2026-11 to `docs/archive/CHANGELOG-2026-10.md`; keep a
   link. Keep `[Unreleased]` intact.
5. Update `docs/README.md` with the archive location.

## Acceptance criteria
- [ ] `wc -l docs/agent-memory.md` below 400.
- [ ] Archive contains the full old text.
- [ ] AGENTS.md references still resolve.

## Tests to add
None.

## Commands to verify
```bash
wc -l docs/agent-memory.md CHANGELOG.md
grep -rn "agent-memory" AGENTS.md docs/README.md
```

## Pitfalls
- Other agents append to these files concurrently: re-read right before
  writing and do not overwrite their new lines.
- Do not use any git restore/checkout to compare versions.
