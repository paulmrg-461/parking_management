# Bay sensors (physical occupancy)

**Status: software complete, hardware pending.** The server, the gateway and
the app are done and tested; the hub firmware and the field pilot are the
remaining waves (`openspec/changes/add-bay-sensors`, tasks 6.x).

A bay sensor reports whether a car is physically standing in a bay. It is
**advisory**: it never changes the capacity, never opens or closes a session
and never blocks a check-in or a check-out. It adds a dot on the board and,
when the physical state disagrees with the system for longer than the grace
window, a discrepancy card the operator can dismiss.

## Model

```text
hub (sensor_hub device) --POST /v1/bays/report--> device-gateway
   |                                                 |
   +-- RS-485 / contact channels                     v
                                       device_bay_report(p_device_id, p_channels, p_full)
                                                     |
                                    bay_sensors (per hub channel, 1..64)
                                                     |
                          bay_effective_state() at read time (debounce, staleness)
                                                     |
                                   bay_occupancy()  -->  app (dot + alerts)
```

Five tables (all RLS-locked; only the RPCs read or write them):

| Table | Holds |
|---|---|
| `bay_sensors` | one row per hub channel: type, threshold, hysteresis, last report, raw value, optional `spot_id` |
| `bay_sensor_events` | state changes (`free`, `occupied`, `error`) with their timestamp; the flapping detector reads it |
| `bay_mismatches` | one open row per `(bay, kind)`: `occupied_unassigned`, `assigned_empty`, `occupied_out_of_service` |
| `bay_sensor_settings` | per-lot `debounce_seconds`, `stale_minutes`, `flap_per_hour`, `mismatch_grace_minutes`, `cooldown_minutes` |
| `bay_sensor_settings` defaults | 20 s, 5 min, 12/h, 3 min, 30 min (a lot without a row gets these) |

One sensor per bay (`unique (spot_id) where spot_id is not null`); deleting a
bay leaves its sensor unmapped, deleting a hub deletes its channels.

### Effective state and health

`bay_effective_state()` is computed when the board is read, not stored:

1. no report yet, or the last report is older than `stale_minutes`, or the
   sensor reports `error` → `unknown`;
2. the reported state has been stable for at least `debounce_seconds` → that
   state;
3. otherwise the previous confirmed state (or `unknown`).

`bay_health()` ranks problems in this order: `unmapped` → `never_seen` →
`stale` → `fault` → `flapping` (≥ `flap_per_hour` changes in the last hour) →
`ok`.

### Discrepancies

`evaluate_bay_mismatches()` (a job) compares each mapped bay with the system:

| Sensor | System | Kind | Opened when |
|---|---|---|---|
| occupied | no open session | `occupied_unassigned` | after `mismatch_grace_minutes` |
| free | open session | `assigned_empty` | after the grace window and the session is older than it |
| occupied | bay out of service | `occupied_out_of_service` | after the grace window |

One open row per `(bay, kind)`; it resolves itself (`auto`) when the system
catches up, when the sensor becomes unreliable (`sensor_unreliable`), or when an
operator dismisses it (`dismissed`, optional note). A dismissed kind cannot
reopen for `cooldown_minutes`. Each open discrepancy notifies the lot members
once (`bay_mismatch`, deduped by id); an unhealthy sensor notifies admins once
per day (`bay_sensor_unhealthy`) and is skipped while its hub is offline.

## Protocol

The hub is a `sensor_hub` device; it authenticates like the camera and the
barrier (`X-Device-Key`, `X-Device-Timestamp`, `X-Device-Seq`).

`GET /v1/bays/config`

```json
{"report_interval_s": 60, "stable_ms": 5000,
 "channels": [{"ch": 1, "type": "ultrasonic", "threshold": 1800,
               "hysteresis": 150, "mapped": true}]}
```

`POST /v1/bays/report` (body ≤ 16 KiB, at most 64 channels per batch)

```json
{"full": false,
 "channels": [{"ch": 1, "state": "occupied", "at": "2026-12-07T15:04:05Z",
               "raw": 1200}]}
```

Response: `{"accepted": 2, "ignored": 0, "created_channels": []}`. Rules:

- an unknown channel creates an unmapped sensor (up to 64 per hub);
- `at` in the future beyond the clock skew → `InvalidReadTimeError`;
- an older `at` than the stored one is counted in `ignored`, not applied;
- the same state again creates no event;
- the whole batch is validated before writing: one bad element writes nothing;
- the gateway strips any `lot`/`spot` in the body: the RPC derives them from the
  device.

`GET /v1/bays/firmware` and `/v1/bays/firmware/:version/image` use the shared
firmware registry (bucket `firmware`, kind `sensor_hub`).

## App

- **Board** (`/`): an 8 px dot on every mapped bay, tinted by the sensor
  (green free, primary occupied, amber stale/flapping, error fault, grey
  unknown). Tooltip and semantic label carry the text, so the signal is never
  colour-only. The dot never changes the cell colour or the counters.
- **Alerts card**: lists the open discrepancies with bay code, kind and plate
  (or age); dismissing one is the only write. Hidden when sensors are off, the
  list is empty, or the read fails.
- **Bay editor** (`/spots`, admin): the sensor block maps a free channel,
  unmaps, and tunes the threshold and hysteresis; operators see it read-only.
- **Sensor settings** (`/spots`, admin, app-bar action): the five limits.

The layer is live-only: `BayOccupancyCubit` is separate from the dashboard, so
nothing is written to the Hive dashboard cache and a sensor failure never blanks
the board.

## Calibration

1. Map the channel and park a car under the sensor; note the raw value.
2. Measure the empty bay. Set `threshold` between the two (default 1800 mm for
   ultrasonic), and `hysteresis` to cover the noise (150 mm by default).
3. Watch a full cycle: the state must flip once, not chatter. If it chatters,
   raise `debounce_seconds` (20 s default) or `hysteresis`.
4. If `flapping` appears with a stable bay, check the cable and the bus
   termination before raising `flap_per_hour`.

## Wiring and bill of materials

Per hub: an ESP32-S3 board with an RS-485 transceiver (MAX3485/ISO3082 on long
buses) and a 12 V supply; per bay: an industrial ultrasonic sensor (e.g.
AJ-SR04M, waterproof) or a magnetic/contact sensor. Shielded twisted pair for
RS-485, termination at both ends, a common ground, and the bus as a daisy chain
(not a star). The hub needs the same pinned CA and provisioning as the barrier
firmware (`edge/bay-hub/`, pending).

## Jobs and operations

`evaluate_bay_mismatches` and `purge_bay_sensor_events` run from
`supabase/jobs.sh`; keep `JOBS_INTERVAL_SECONDS=60` so the grace window and the
alerts stay meaningful. Events are purged with the other retention jobs.

Troubleshooting:

| Symptom | Check |
|---|---|
| dots never appear | `bay_occupancy()` returns `sensors_enabled: false` → no channel reported yet, or the hub is not enabled |
| dot grey | sensor unmapped, never seen, stale or reporting `error` |
| discrepancies for every bay | the direction of the threshold is inverted for the sensor type |
| alerts re-open after dismissal | the cooldown is shorter than the real mismatch |
| one bay never updates | channel above 64, bad RS-485 address, or the hub batch is rejected (see `ignored`) |

## Known limits

- The pilot has not run: thresholds, debounce and the 98 % agreement target are
  expectations, not measurements.
- Sensors do not detect a vehicle leaving through another bay; the board shows
  what the sensor sees, and a wrong reading only ever produces a discrepancy.
- No bay-level history screen yet; `bay_sensor_events` keeps the data for one.
