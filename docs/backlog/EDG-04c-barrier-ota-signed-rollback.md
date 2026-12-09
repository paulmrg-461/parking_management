# EDG-04c: Barrier firmware, signed OTA images with rollback

Priority P3 | Size L | Depends on: EDG-04a | Status: todo

## Goal
The barrier accepts only signed firmware images, with automatic rollback if the
new image does not confirm itself.

## Context
No barrier firmware exists yet (see EDG-04a). `docs/barrier-control.md` has a
"firmware contract, retention and rollback" section for commands, not for OTA.
Server side: firmware inventory is platform-admin only (CHANGELOG "firmware").
Use the same Ed25519 verifier port, but a DIFFERENT key (release signing key)
than the command key.

## Scope
Touch: `edge/barrier/firmware/` OTA module, a hardware-free state machine in
`edge/common/device_core` (`ota_state.h/.cpp`), tests, docs.
Out of scope: the server rollout UI.

## Steps
1. Tests first for the state machine (host): `Idle -> Downloading -> Verifying
   -> Pending(confirm) -> Confirmed`; failure in verify -> `Idle` (old image
   kept); reboot while `Pending` without confirm -> `RolledBack`; version
   downgrade refused unless explicitly allowed; image hash mismatch refused.
2. Implement the state machine with ports (`Storage`, `Clock`,
   `SignatureVerifier`, `FlashWriter`).
3. ESP-IDF layer: use `esp_ota_ops` (`esp_ota_begin/write/end`,
   `esp_ota_mark_app_valid_cancel_rollback`, app rollback enabled in
   sdkconfig `CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE=y`).
4. Document key generation, signing step, and the rollback test procedure.

## Acceptance criteria
- [ ] State-machine tests cover all transitions above.
- [ ] Unsigned/wrongly signed image never reaches the boot partition.

## Tests to add
Step 1.

## Commands to verify
```bash
cd edge/common/device_core && pio test -e native
```

## Pitfalls
- The barrier must remain safe (closed, local photocell logic) during OTA.
- Never reuse the command-signing key for images.
