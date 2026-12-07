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
| `ports.h` | `Clock` (monotonic ms + wall clock), `Storage` (persistent u32/u64), `Rng` (unit double) |
| `backoff` | exponential retry with a cap and jitter; `reset()` after a success |
| `seq_counter` | `seq = (boot << 32) | n`, boot persisted before the first send |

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

## Ports on the device

The ESP-IDF layer implements the three ports: `Clock` from `esp_timer` plus
SNTP, `Storage` on encrypted NVS with commit-before-return, `Rng` from the
hardware RNG. Nothing here allocates after `begin()`.
