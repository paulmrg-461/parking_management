# EDG-04b: Barrier firmware, command JSON parser

Priority P3 | Size M | Depends on: none | Status: todo

## Goal
Parse the gateway's command JSON (`GET /v1/barrier/commands/next`) into a
`BarrierCommand` without heap allocation surprises.

## Context
`BarrierCommand` (`edge/common/device_core/include/device_core/barrier_command.h`,
fields incl. `issued_at`, `expires_at`, `nonce[33]`, `hold_ms`, `max_open_s`,
command id uuid, device id) and `canonical_message()` exist. The gateway
response format is in `docs/barrier-control.md` "Device protocol" and
`supabase/volumes/functions/device-gateway/signing_fixtures.ts` /
`edge/barrier/test/vectors/command_v1.json`.

## Scope
Touch: new `edge/common/device_core/include/device_core/command_json.h` +
`src/command_json.cpp` (hardware-free), tests in `test/`.
Out of scope: HTTP client, crypto.

## Steps
1. Tests first (Unity, `test/test_command_json.cpp`): parse the vector's JSON
   -> fields equal; missing field -> error; wrong type -> error; oversized
   string (nonce > 32) -> error; extra unknown fields ignored; truncated JSON
   -> error; duplicate keys -> last wins or error (decide and document).
2. Implement a minimal, fixed-buffer parser (no dynamic allocation). If you
   pick a library, use `cJSON` (ESP-IDF ships it) behind an interface so the
   host tests use the same code path; prefer a ~150-line hand-written scanner
   for objects of flat string/number fields.
3. Output `BarrierCommand` + signature base64 buffer (`char sig[89]`).
4. Fuzz-ish test: 1000 random truncations of the sample never crash.

## Acceptance criteria
- [ ] `pio test -e native` green with `-Wall -Wextra -Werror`.
- [ ] No `new`/`malloc` in the parser (grep).

## Tests to add
Listed in step 1 and 4.

## Commands to verify
```bash
cd edge/common/device_core && pio test -e native
```

## Pitfalls
- JSON numbers for epoch seconds are int64: do not parse through `float`.
- Keep the repo's C++ standard (`gnu++17`) and warning flags.
