# EDG-04a: Barrier firmware, Ed25519 verification port (mbedTLS or libsodium)

Priority P3 | Size L | Depends on: none | Status: todo

## Goal
A production `SignatureVerifier` for the ESP32 barrier using a real Ed25519
library, passing the shared test vector.

## Context
The barrier firmware does not exist yet; only the hardware-free core does:
`edge/common/device_core` (`barrier_command.h`, `barrier_command.cpp`, ports in
`ports.h`, tests in `test/`, run with `pio test -e native`). The verifier takes
an injected `SignatureVerifier` port; the host test uses OpenSSL against the
vector `edge/barrier/test/vectors/command_v1.json` (see the comment in
`platformio.ini`). The ESP-IDF build must supply its own implementation. Wire
contract: `supabase/volumes/functions/device-gateway/signing.ts`, doc
`docs/barrier-control.md`.

## Scope
Touch: new `edge/barrier/firmware/` (ESP-IDF component `ed25519_verifier`),
a test that runs on the host with the same vector, `docs/barrier-control.md`.
Out of scope: OTA (EDG-04c), JSON (EDG-04b), changing the canonical message.

## Steps
1. Read `ports.h` for the `SignatureVerifier` interface and
   `test/test_barrier_command.cpp` for how the vector is used.
2. Choose a library available in ESP-IDF: libsodium component
   (`crypto_sign_verify_detached`) is simplest; mbedTLS lacks Ed25519 in some
   versions (check the IDF version in your answer first).
3. Implement `class Ed25519Verifier : public SignatureVerifier` with
   `verify(msg, len, sig64, pubkey32)`; constant-size checks, reject non-64-byte
   signature, return bool only.
4. Host test: compile the same class against libsodium on Linux
   (`libsodium-dev`) in a new `pio` env `native_sodium`, run the vector:
   valid passes, one flipped bit in message/signature fails.
5. Document the IDF version and component name.

## Acceptance criteria
- [ ] Vector test passes in the host env; flipped-bit tests fail as expected.
- [ ] `pio test -e native` (existing env) still passes unchanged.

## Tests to add
Vector + tamper tests (step 4).

## Commands to verify
```bash
cd edge/common/device_core && pio test -e native
cd edge/barrier/firmware && pio test -e native_sodium
```

## Pitfalls
- The test public key is refused in release builds (`kTestKeyInRelease`);
  do not change that.
- Never log signatures or keys.
