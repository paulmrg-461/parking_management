# OPS-08: Fix the `deno check` type error in push-dispatch

Priority P1 | Size S | Depends on: none | Status: todo

## Goal
`deno check supabase/volumes/functions/push-dispatch/index.ts` passes.

## Context
Verified 2026-12-09: error TS2769 at `index.ts:101`:
`crypto.subtle.importKey('pkcs8', pemToBytes(account.private_key), ...)`;
`pemToBytes` (line ~77) returns `Uint8Array` (`ArrayBufferLike`) but
`BufferSource` requires `ArrayBuffer`-backed arrays in the current Deno
typings. Runtime behavior is correct; only the type is wrong.
(Also failing for unrelated reasons: `hello` (4 errors) and `main` (12): they
are edge-runtime entrypoints; do not touch them in this task.)

## Scope
Touch: `supabase/volumes/functions/push-dispatch/index.ts`.

## Steps
1. Run the check and confirm the error.
2. Change the helper signature to return `Uint8Array<ArrayBuffer>`:
   `function pemToBytes(pem: string): Uint8Array<ArrayBuffer>` and create the
   array with `new Uint8Array(new ArrayBuffer(binary.length))`.
3. Re-run the check; run the Deno tests.

## Acceptance criteria
- [ ] `deno check` for that file reports no error.
- [ ] No runtime change (same bytes).

## Tests to add
None needed (type-only). If push-dispatch has a test for JWT signing, run it.

## Commands to verify
```bash
deno check supabase/volumes/functions/push-dispatch/index.ts
deno test --allow-env --allow-read supabase/volumes/functions
```

## Pitfalls
- Do not use `as any`.
- Optionally add `deno check` of every non-entrypoint `index.ts` to CI in a
  separate commit (ask first).
