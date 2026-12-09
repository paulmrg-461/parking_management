# `device_core` — shared, hardware-free firmware core

The ESP32 devices (barrier controller and sensor hub) share the logic that has
nothing to do with pins: the request sequence, the retry backoff and the ports
they talk to. It lives here so it can be tested on the host, with no board, no
network and no ESP-IDF.

```bash
cd edge/common/device_core
pio test -e native
```

The `native` environment builds with `-Wall -Wextra -Werror`; a warning is a
failure.

## Modules

| Module | Responsibility |
|---|---|
| `ports.h` | `Clock` (monotonic ms + wall clock), `Storage` (persistent u32/u64, reads are tri-state: ok / not found / error), `Rng` (unit double), `SignatureVerifier` (Ed25519, injected) |
| `backoff` | exponential retry with a cap and jitter; `reset()` after a success |
| `seq_counter` | `seq = (boot << 32) | n`, boot persisted before the first send; `n` is RAM-only (no per-request flash write) |
| `barrier_command` | verifies the signed barrier "open" command: canonical message, Ed25519 via the port, device id, `max_open_s`, expiry, replay high-water mark, test-key refusal in release |

## Why the sequence looks like that

The device gateway rejects a `seq` that is not strictly greater than the last
one it stored (`DeviceReplayError`), which is what stops a captured request from
being replayed. Two consequences:

- the boot counter is **persisted and incremented at start-up**, so a power cut
  between two boots can never repeat numbers;
- `seq` must stay a JavaScript safe integer (< 2^53) because the gateway runs on
  Deno, so the boot counter is capped at 21 bits (2 097 151 boots). A device
  that exhausts it fails closed and must be re-provisioned.

If the server answers `DeviceReplayError` with its `last_seq`, `adopt()` moves
past it (one retry), which recovers a device whose NVS was restored from a
backup.

## Barrier command verification

`barrier_command` is checked against `edge/barrier/test/vectors/command_v1.json`
(the same vector the gateway tests sign). The host test wires the
`SignatureVerifier` port to OpenSSL (`-DDEVICE_CORE_TEST_OPENSSL -lcrypto`,
needs `libssl-dev`), so the vector's real Ed25519 signature is verified on the
host. Without that flag the signature tests are *ignored*, never faked. On the
device wire the port to mbedTLS/libsodium (the core ships no crypto).

- Replay: `issued_at` must exceed the persisted `cmd_hw` high-water mark
  (UUIDs are not ordered); the mark is committed before the command is accepted.
- Unsynced clock (epoch < 2024-01-01): expiry cannot be checked, so a command
  is accepted only if a mark exists and the replay check passes.
- Release builds: compile with `-DDEVICE_CORE_RELEASE`; the public TEST key is
  then refused (`kTestKeyInRelease`) on every command.

## Ports on the device

The ESP-IDF layer implements the three ports: `Clock` from `esp_timer` plus
SNTP, `Storage` on encrypted NVS with commit-before-return, `Rng` from the
hardware RNG. Nothing here allocates after `begin()`.
