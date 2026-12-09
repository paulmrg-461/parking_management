# EDG-02: Real `detector_ms_p95` in the LPR heartbeat

Priority P2 | Size S | Depends on: none (pairs with EDG-01) | Status: todo

## Goal
The heartbeat reports the measured detector latency (p95) instead of `0.0`.

## Context
`edge/lpr/lpr_edge/service.py` line ~142: `detector_ms_p95=0.0` is hard-coded in
`heartbeat()`. `edge/lpr/lpr_edge/health.py` builds the payload
(`heartbeat_payload(..., detector_ms_p95, ...)`, key `detector_ms_p95`).
The watchdog "only fires while inference is expected to" (health.py header).

## Scope
Touch: `service.py`, a new tiny `LatencyWindow` class (in `health.py` or
`metrics.py`), where the detector is called (`service.py` read path), tests.

## Steps
1. Test first (`edge/lpr/tests/test_service.py` + new
   `test_latency_window.py`): window of N=200 samples returns the nearest-rank
   p95; empty window returns 0.0; `heartbeat()` payload contains the value of
   the last samples.
2. Implement `LatencyWindow(maxlen=200)` with `add(ms)` and `p95()` using
   `collections.deque`.
3. Measure with `time.monotonic()` around the detector call in the service;
   add to the window.
4. Pass `self.latency.p95()` into `heartbeat_payload`.

## Acceptance criteria
- [ ] `grep -n "detector_ms_p95=0.0" edge/lpr` returns nothing.
- [ ] Tests green.

## Tests to add
As in step 1.

## Commands to verify
```bash
cd edge/lpr && python -m pytest -q
```

## Pitfalls
- Use the monotonic clock, not wall time (the service keeps both).
- Keep the heartbeat payload keys unchanged (gateway validates them).
