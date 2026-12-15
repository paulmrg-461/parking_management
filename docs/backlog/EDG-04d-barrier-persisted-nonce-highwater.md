# EDG-04d: Barrier firmware, persisted `cmd_hw` high-water mark (NVS)

Priority P3 | Size M | Depends on: none | Status: todo

## Goal
An ESP-IDF `Storage` adapter that persists the replay high-water mark safely
across power cuts.

## Context
`BarrierCommandVerifier` (`edge/common/device_core/src/barrier_command.cpp`)
commits the high-water mark (storage key `cmd_hw`, `BarrierConfig::high_water_key`)
BEFORE returning `kAccepted`, so a power cut right after "open" cannot replay
it; storage errors fail closed (`kStorageError`). The `Storage` port is in
`include/device_core/ports.h`. `seq_counter.cpp` shows the "no NVS write per
request" pattern used for sequence numbers.

## Scope
Touch: `edge/barrier/firmware/` NVS adapter + a host fake with fault
injection if missing in `test/`, tests, docs.

## Steps
1. Read `ports.h` and the existing fake storage used in
   `test/test_barrier_command.cpp`.
2. Tests first (host, fake storage): write failure -> verifier returns
   `kStorageError` and does NOT open; read after write returns the value;
   value monotonic across a simulated reboot (new verifier instance, same
   storage).
3. Implement the NVS adapter: `nvs_set_i64` + `nvs_commit` in one call; return
   false on any error; open the namespace once at boot.
4. Wear: one write per ACCEPTED command only (never on rejected ones).

## Acceptance criteria
- [ ] Fault-injection tests pass in `pio test -e native`.
- [ ] Documented NVS namespace/key and wear estimate (commands per day).

## Tests to add
Step 2.

## Commands to verify
```bash
cd edge/common/device_core && pio test -e native
```

## Pitfalls
- Do not erase NVS on firmware update (it would reset the high-water mark and
  re-enable replay of captured commands).
