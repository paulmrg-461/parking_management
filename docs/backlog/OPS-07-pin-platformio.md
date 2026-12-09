# OPS-07: Pin PlatformIO in CI

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
CI installs a fixed PlatformIO version.

## Context
`.github/workflows/ci.yml` (job testing the device core, ~lines 176-190) runs
`pip install platformio` unpinned, so a new release can break CI. The local
version is visible with `pio --version`. The test env is `native` in
`edge/common/device_core/platformio.ini`.

## Scope
Touch: `.github/workflows/ci.yml` only.

## Steps
1. `pio --version` locally (record it); run
   `cd edge/common/device_core && pio test -e native` to confirm green.
2. Change the CI line to `pip install "platformio==<version>"`.
3. Optionally cache `~/.platformio` (`actions/cache` pinned by commit SHA like
   the other actions; copy the style of existing `uses:` lines).

## Acceptance criteria
- [ ] Version pinned; CI YAML still valid (`python -c "import yaml;yaml.safe_load(open('.github/workflows/ci.yml'))"`).

## Tests to add
None.

## Commands to verify
```bash
cd edge/common/device_core && pio test -e native
python -c "import yaml;yaml.safe_load(open('.github/workflows/ci.yml'))"
```

## Pitfalls
- Pin actions by full commit SHA with a version comment, as the file does.
