# OPS-09: Decide and apply a Deno formatting style

Priority P3 | Size S | Depends on: none | Status: blocked: needs user decision

## Goal
Pick a formatter style for `supabase/volumes/functions` and enforce it.

## Context
`deno fmt --check supabase/volumes/functions` reports 127 of 128 files not
formatted (the code uses no-semicolon, single-quote style; Deno's default is
semicolons + double quotes). Config file: `supabase/volumes/functions/deno.jsonc`
(no `fmt` section).

## Decision needed from the human
A) Keep the existing style: add `"fmt": {"semiColons": false, "singleQuote":
true, "lineWidth": 100}` to `deno.jsonc` so `deno fmt --check` passes with a
small diff. B) Adopt Deno defaults (huge diff). C) Do nothing.
Recommend A.

## Scope (A)
Touch: `deno.jsonc`; only the files `deno fmt` changes after the config;
CI step `deno fmt --check` (new, optional).

## Steps
1. Add the `fmt` options; run `deno fmt --check supabase/volumes/functions`;
   tune options until the diff is minimal (count files).
2. Run `deno fmt supabase/volumes/functions` (this folder only).
3. Run the Deno tests.
4. Add `deno fmt --check` to the CI Deno job (commit SHA pinned actions).

## Acceptance criteria
- [ ] `deno fmt --check` passes; tests green; diff reviewed to be format-only.

## Tests to add
None.

## Commands to verify
```bash
deno fmt --check supabase/volumes/functions
deno test --allow-env --allow-read supabase/volumes/functions
```

## Pitfalls
- Never run `deno fmt` outside that folder.
- Do a format-only commit with no logic changes.
