# EDG-05: Server re-issue for the same-second barrier command collision

Priority P3 | Size M | Depends on: none | Status: todo

## Goal
Two barrier commands signed in the same second do not lose the second one.

## Context
The firmware verifier requires `issued_at` strictly greater than the persisted
high-water mark (`edge/common/device_core/include/device_core/barrier_command.h`
header comment: "Two commands signed within the same second collide on the
high-water mark; the second is rejected as a replay and the server must
re-issue it."). Server: commands table `barrier_commands`
(`0136_barrier_commands.sql`, `issued_at timestamptz`), issuing in
`barrier_issue_command` (`0137_barrier_issue.sql`), signing/serving in
`supabase/volumes/functions/device-gateway/` (`signing.ts`,
`routing.ts`, `barrier_test.ts`), device protocol in `docs/barrier-control.md`.

## Scope
Touch: new migration (or Edge Function logic, see Step 1), `signing.ts`, tests.
Out of scope: firmware.

## Steps
1. Decide where to fix it and write the decision in your answer:
   (a) at signing time in the gateway: when serving a command whose
   `issued_s <= last issued_s served to that device`, bump to
   `last + 1` (still before `expires`) and sign that; or
   (b) in SQL at insert (`issued_at` monotonic per device). (a) is simpler
   (no schema change).
2. Tests first (Deno `barrier_test.ts`): two commands created in the same
   second for one device are served with strictly increasing `issued` values;
   different devices do not interact; an expired bumped command is dropped;
   `signing_test.ts` vector for the existing format stays valid.
3. Implement per the decision; keep the canonical message format
   `parking-barrier-v1|<uuid>|<device>|open|<issued>|<expires>|<nonce>|<hold>|<max_open>`.
4. Update `docs/barrier-control.md` (remove the "server must re-issue" TODO).

## Acceptance criteria
- [ ] Serving order test passes; existing Deno tests green.
- [ ] Docs updated.

## Tests to add
As in step 2.

## Commands to verify
```bash
deno test --allow-env --allow-read supabase/volumes/functions/device-gateway
sh docs/backlog/run-sql-suite.sh   # only if SQL changed
```

## Pitfalls
- Never sign a command with `issued` after `expires`.
- Do not change the shared test vector `edge/barrier/test/vectors/command_v1.json`
  unless you regenerate it with the repo tool and update the C++ test.
