# check-in Specification

## Purpose
TBD - created by archiving change check-in. Update Purpose after archive.
## Requirements
### Requirement: Check in a vehicle
An authenticated user SHALL be able to check in a vehicle by plate, opening a
parking session and optionally attaching evidence photos.

#### Scenario: Check in an existing vehicle
- **WHEN** an authenticated user checks in a vehicle with a known plate and one
  or more photos
- **THEN** the system creates an open parking session with the current time as
  entry time, stores each photo, and returns the session with its photos

#### Scenario: Check in without photos
- **WHEN** an authenticated user checks in a vehicle with a known plate and no
  photos
- **THEN** the system creates the open parking session with no evidence photos

### Requirement: Unknown plate is rejected
The system SHALL reject a check-in for a plate that does not match any
registered vehicle.

#### Scenario: Unknown plate
- **WHEN** a user checks in a plate that has no matching vehicle
- **THEN** the system rejects the request with a not-found error

### Requirement: Duplicate open session is rejected
The system SHALL reject a check-in for a vehicle that already has an open
parking session.

#### Scenario: Vehicle already checked in
- **WHEN** a user checks in a vehicle that already has an open session
- **THEN** the system rejects the request with a conflict error

### Requirement: The stay keeps its category
The system SHALL store on each parking session the category it entered with, a category of the session's lot, and SHALL use it for the fare, the capacity and the reports of that session. A category change made by another lot SHALL NOT affect it. WHEN an admin sets a vehicle's category to one of the lot that hosts its open session, THE SYSTEM SHALL apply it to that session. The system SHALL NOT change the category of a closed session.

#### Scenario: Another lot changes the vehicle
- **WHEN** a car is parked at lot 1 and an admin of lot 2 changes the category of the same plate
- **THEN** lot 1 keeps charging, counting and reporting the stay in its own category

#### Scenario: Own correction
- **WHEN** an admin of lot 1 changes that car to a motorcycle of lot 1
- **THEN** the open session is charged with the motorcycle tariff

### Requirement: Entry time limits
The system SHALL reject with `InvalidEntryTimeError` a check-in whose client entry time is more than 5 minutes in the future or more than 7 days in the past.

#### Scenario: Device clock at 1970
- **WHEN** a check-in arrives with an entry time of 1970
- **THEN** it is rejected and no session is opened

#### Scenario: Offline for days
- **WHEN** an offline check-in is replayed with an entry time of six days ago
- **THEN** the session opens with that entry time

### Requirement: Retries of a running check-in
WHEN a check-in arrives with the idempotency key of a check-in that is still running, THE SYSTEM SHALL wait for it and return its stored answer.

#### Scenario: Same key in flight
- **WHEN** the app retries a check-in before the first call has finished
- **THEN** both calls return the same session and none raises `DuplicateOpenSessionError`

### Requirement: List open sessions
An authenticated user SHALL be able to list all currently open parking
sessions.

#### Scenario: Fetch open sessions
- **WHEN** an authenticated user requests the open session list
- **THEN** the system returns every session with status open, including vehicle,
  operator, and entry time

### Requirement: Unauthenticated check-in is rejected
The system SHALL reject a check-in request from an unauthenticated caller.

#### Scenario: Missing credentials
- **WHEN** an unauthenticated caller attempts to check in a vehicle
- **THEN** the system rejects the request with an unauthorized error

### Requirement: Offline check-in queues instead of failing
When a check-in attempt fails due to a network failure (not a business-rule
rejection), the system SHALL queue it for automatic replay instead of
failing the operator's action.

#### Scenario: Check in while offline
- **WHEN** an authenticated user checks in a known-plate vehicle (with or
  without photos) while the device has no connectivity
- **THEN** the app persists the photos locally, queues the check-in for
  replay, and shows the session with a pending-sync status instead of an
  error

#### Scenario: Queued check-in replays once online
- **WHEN** connectivity is restored after a check-in was queued
- **THEN** the app resubmits the same plate and photos, and the session
  becomes a normal open session once the server confirms it

#### Scenario: Business-rule rejection still fails immediately
- **WHEN** a check-in is attempted for an unknown plate or a vehicle that
  already has an open session, regardless of connectivity
- **THEN** the system rejects it immediately and does NOT queue it for
  replay

### Requirement: Rate locked and shown at check-in
WHILE the lot has dynamic pricing enabled, the system SHALL store on every new open session the rate locked at entry (`pricing_lock`), the check-in screen SHALL show the current rate before the operator confirms, and the entry receipt SHALL show the locked rule when the device is online. A lot with pricing disabled SHALL see no change.

#### Scenario: Locked at entry
- **WHEN** a car enters while a matching rule exists
- **THEN** the session stores its `pricing_lock` and the entry receipt shows the rule name

#### Scenario: Disabled lot unchanged
- **WHEN** a car enters in a lot with pricing disabled
- **THEN** no lock is stored and the receipt has no rate line

#### Scenario: Offline entry receipt
- **WHEN** a check-in is queued offline
- **THEN** the pending receipt says the rate is confirmed when synced and shows no rate

### Requirement: Loyalty progress at check-in
WHILE the lot has the loyalty program enabled and the device is online, the check-in screen SHALL show the progress of the typed plate ("Visit n of N") and a reward badge when a reward is available. The information SHALL be advisory: no check-in SHALL be blocked or delayed by its absence or failure, and a queued offline check-in SHALL be unaffected.

#### Scenario: Chip while typing a known plate
- **WHEN** the operator enters a plate with progress 3 of 5
- **THEN** the screen shows "Visit 4 of 5"

#### Scenario: Failure never blocks
- **WHEN** the status request fails or the device is offline
- **THEN** the chip is hidden or shows a retry and the check-in can be confirmed

### Requirement: Guided photo capture
The check-in form SHALL show a non-blocking guidance banner and angle chips above the evidence photo strip that name the next suggested angle (front-left, front-right, rear-right, rear-left, then a close-up of any damage) and offer an illustration with the capture rules (about 3 m away, whole vehicle in frame, avoid backlight, repeat the same corners at exit). The guidance MUST be UI-only: it MUST NOT make photos mandatory, change the number or size limits of photos, change the upload paths, or change the parameters of the `check_in` RPC.

#### Scenario: Banner names the next angle
- **WHEN** the operator has captured one photo
- **THEN** the banner reads "Next photo: front-right corner" in the app language and the first chip is marked as captured

#### Scenario: Check-in without photos still works
- **WHEN** the operator submits the check-in with no photos
- **THEN** the check-in succeeds exactly as before

#### Scenario: Submission payload unchanged
- **WHEN** the operator submits with three photos
- **THEN** the photos and RPC parameters sent are the same as before this change

### Requirement: Country-aware plate hint
THE plate field SHALL normalize what the operator types (upper case, no whitespace; for BR and US also no hyphens or dots) and SHALL show a non-blocking hint WHEN the plate does not match the lot country's usual formats: CO `ABC123` (cars) and `ABC12D`/`ABC12` (motorcycles); BR Mercosur `ABC1D23` and old `ABC1234`; US 2 to 8 letters or digits. The hint SHALL NOT prevent check-in, and the server's plate acceptance SHALL NOT change.

#### Scenario: Mercosur plate in Brazil
- **WHEN** an operator of a BR lot types `abc-1d23`
- **THEN** the field holds `ABC1D23` and shows no hint

#### Scenario: Unusual plate in Colombia
- **WHEN** an operator of a CO lot types `R12345`
- **THEN** a hint says the plate is unusual for Colombia and check-in is still allowed

