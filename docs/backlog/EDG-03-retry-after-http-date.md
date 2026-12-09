# EDG-03: Parse the HTTP-date form of `Retry-After`

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
The LPR gateway client honors `Retry-After: Wed, 21 Oct 2026 07:28:00 GMT`
as well as the seconds form.

## Context
`edge/lpr/lpr_edge/gateway.py` `_retry_after(headers)` (line ~287) only does
`float(value)`; an HTTP-date returns `None` (no hint). The result is clamped
to `[0, MAX_RETRY_AFTER_S]`. The device core / other clients may have the same
gap (`edge/common/device_core/include/device_core/backoff.h`): check, but fix
only Python here.

## Scope
Touch: `edge/lpr/lpr_edge/gateway.py`, `edge/lpr/tests/test_gateway*.py`.

## Steps
1. Tests first: seconds ("30" -> 30.0), HTTP-date in the future (relative to an
   injected `now`) -> seconds until then, date in the past -> 0.0, garbage ->
   None, NaN -> None, huge -> clamped to `MAX_RETRY_AFTER_S`.
2. Implement with `email.utils.parsedate_to_datetime` (timezone-aware; naive
   -> assume UTC). Add an optional `now` parameter (default
   `datetime.now(timezone.utc)`) so tests are deterministic. Max 2 params.
3. Keep the existing clamp and NaN guard.

## Acceptance criteria
- [ ] All 6 cases covered and green.

## Tests to add
As above.

## Commands to verify
```bash
cd edge/lpr && python -m pytest -q
```

## Pitfalls
- `parsedate_to_datetime` raises on bad input in newer Pythons: catch
  `(TypeError, ValueError)`.
- Device clock may be wrong: clamp protects the loop.
