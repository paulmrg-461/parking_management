# OPS-03: Real smoke of LPR `--config` with an RTSP camera under systemd

Priority P3 | Size M | Depends on: camera hardware | Status: todo (manual)

## Goal
Run `lpr_edge --config` with a real RTSP camera as a systemd service and
confirm reads reach the gateway.

## Context
Unit tests cover the run loop, `sd_notify`, backoff, retries
(`edge/lpr/tests/`), but there is no run against a real camera. Files:
`edge/lpr/lpr_edge/__main__.py` (`--config`), `edge/lpr/config/`,
`edge/lpr/systemd/`, `docs/lpr-gate.md`, `docs/operations-systemd.md`.

## Scope
Touch: `docs/lpr-gate.md` (results/troubleshooting), possibly the unit file if
the smoke shows a defect. Out of scope: detector changes (EDG-01).

## Steps
1. Ask the human for camera URL/credentials; store the RTSP URL in the
   `rtsp_url_file` (mode 600), never in the config in git.
2. Install the unit from `edge/lpr/systemd/`, `systemctl start`, check
   `systemctl status` shows `Active: active (running)` and `READY=1` was sent
   (no start timeout).
3. Drive a vehicle (or a plate printout) in front of the camera; check
   `journalctl -u <unit>` for a read, a heartbeat, and the event in the
   operator inbox.
4. Pull the network cable for 2 minutes: events queue, then flush (outbox).
5. Kill the camera stream: watchdog notices (`stall_seconds`) and recovers.
6. Write the outcome and fixes in `docs/lpr-gate.md`.

## Acceptance criteria
- [ ] Read -> event visible in the app.
- [ ] Outbox drains after network return; stall recovery observed.

## Tests to add
If you find a bug, add a pytest first (`edge/lpr/tests`), then fix.

## Commands to verify
```bash
cd edge/lpr && python -m pytest -q
systemctl status <lpr unit>
journalctl -u <lpr unit> -n 100 --no-pager
```

## Pitfalls
- Logs must stay redacted (no RTSP credentials); verify.
