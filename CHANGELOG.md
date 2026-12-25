# Changelog

All notable changes to this project are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project aims at [Semantic Versioning](https://semver.org) once it
publishes its first release. **The project is pre-1.0: there are no tagged
releases yet; everything below is unreleased work on `feature/supabase`.**

## [Unreleased] — 2026-12-24 (check-out, write safety, booking protection)

### Check-out with large text
- **Fixed** on a phone with large text the search bar and the notices filled the
  check-out page and left no room for the cars. They now scroll away with the list.

### Barrier, plate cameras and devices
- **Fixed** the barrier opening with no car in front (`0203`): confirming a read
  whose pass had already opened, repeating a confirmation after a lost answer,
  and reads, check-ins or check-outs that arrive late from an offline queue.
- **Fixed** the gateway signing a repeated delivery as a new command: a barrier
  that lost one answer could open twice.
- **Fixed** openings that never happened, in silence (`0203`): an overdue command
  swallowed the next one, and two commands in one second were refused as a replay.
- **Fixed** one read becoming two stays when two operators confirmed it, and
  photos left without their evidence row (`0203`).
- **Fixed** `evidence-archive`: a module was missing from the repository, so after a
  clean checkout it did not start and no photo or read was ever deleted. Its dry run
  no longer deletes rows, and the rows wait until their files are deleted.
- **Fixed** the damage comparison, which failed with photos over about 100 KB.
- **Fixed** the LPR edge service: colours of the snapshots (red and blue were
  swapped), frames lost during an outage, watchdog restarts with a slow network,
  snapshots lost after a network error, and heartbeats that did not recover from a
  wrong clock. A camera without frames is no longer reported as working.
- **Fixed** devices (`0204`): one log line per rejected request without limit, older
  firmware offered to an updated device, and daily alerts of a disabled hub.
- **Added** a notice in Devices when a connected camera gives no image, and an error
  when the phone camera cannot open (plate scan, entry and exit photos).

### Deploy and recovery (rehearsed from `0167` to `0198`)
- **Fixed** photos after a restore: uploads could fail for minutes because the gateway
  kept the old address of Storage, and old photos and videos lost their type
  (`application/octet-stream`) and cache time. `restore.sh` now restarts the gateway,
  writes the types again from the database (old backups too), waits for the
  migrations and fails if a photo cannot be uploaded. The gateway drops an address as
  soon as it leaves DNS, also outside a restore.
- **Added** `docs/runbook-deploy.md` (steps, measured downtime, way back) and
  `supabase/preflight.sh`, a read-only check of `.env` and the host that never
  prints a value.
- **Fixed** `restore.sh`: over a database with newer migrations it left a mix of both
  versions and a stopped stack, and `--no-owner` gave every function to the
  superuser. It now restores into a new database and swaps the names.
- **Fixed** `backup.sh`: failed runs pushed good backups out of the retention, photos
  that could not be read were skipped in silence, and a missing `rclone` was only a
  warning. Backups are now readable only by their owner.
- **Fixed** `migrate.sh`: two runs at once failed, a run without a reachable database
  waited for ever, and any `POSTGRES_PORT` other than 5432 was ignored.
- **Fixed** `generate-env.sh`: a second run changed the keys and addresses in use, and
  the public example `SECRET_KEY_BASE` was kept. Run `preflight.sh` to see whether
  your installation has it.
- **Changed** `healthcheck.sh` fails on migrations not applied and on a stopped
  `supabase-jobs`, and its webhook also reports old backups, a full disk and
  scheduled jobs that fail or stop.
- **Added** `POSTGRES_BIND_ADDRESS`: the documented `POSTGRES_PORT=127.0.0.1:5432`
  stopped the stack.

### Server gaps (`0201`, `0202`)
- **Fixed** push notices for users without a device held places in the queue of
  `push-dispatch` and delayed the others. They are closed without counting as
  failures. A device registered later, or that changes hands, gets no old notices.
- **Fixed** notices that failed three times were stored as sent, so
  `healthcheck.sh` and the diagnostics page always showed 0.
- **Added** limits for the error reports of the app: repeats are counted in one
  report, 30 per user and 500 in total in 24 hours, and a size for the context.
- **Fixed** `admin-users` could leave a lot without an active admin when it
  deactivated, deleted or demoted a user, also with two requests at once. The app
  showed the code `LastAdminError`; it now says how to go on.
- **Fixed** a car that entered while it was on the waitlist kept its turn, and was
  offered a place (with a WhatsApp) when it left. The check-in closes the turn.
- Deploy the migrations first, then `push-dispatch` and `admin-users`.

### Offline queue, storage and desk
- **Fixed** the app did not start, or could not queue, when the encryption key of the
  device was lost or its keystore was locked. The queue goes on in a second box; the
  old one stays on disk and the admin is told.
- **Fixed** on the web, encrypted boxes failed to open now and then, and two tabs could
  write over each other's queued work.
- **Fixed** queued work was refused or stopped by an expired session without network, a
  wrong device clock, a database restart, a disk error or a change of user half way.
  An expired token is renewed once and the request is sent again.
- **Fixed** photos of a check-in were deleted before the queue had settled it.
- **Fixed** a failing local copy hid lists (monthly passes too) and refused saves, and a late answer could be
  kept as the copy of another lot.
- **Fixed** saving the settings put back old values over the change of another admin.
- **Fixed** a stay over the change to winter time could cost 0, and nights with a clock
  change split their hours wrongly (`0205`). Zones without a clock change, such as
  Bogotá, are charged the same as before.
- **Added** closing a shift sends the queued charges first and warns when some stay
  behind; tariffs that are active but not charged, because an older one of the same
  type is active, are marked in the list and announced in the form.
- **Fixed** receipts: long values were cut on 80 mm paper, accents came out as other
  symbols on Bluetooth printers (they now print the plain letter), and a print or scan
  that could not start said nothing.
- **Fixed** the home showed old numbers as current after a failed refresh, and the list
  of lot members loaded for ever when it failed.

### Added
- **Invoice a monthly pass payment later**: Mensualidades lists the paid charges
  without a document in «Pagos sin factura» (`0187`), with the same form and
  result notice as the vehicle history.
- **The customer of an invoice survives a failure** (`0186`): when an invoice
  typed at the desk cannot be issued, or its payment waits in the offline queue,
  the customer is kept (on the server, or in the device's queue until it
  connects) and the scheduled job issues the invoice with it, instead of a POS
  document without it. It is deleted once used, or after 30 days.
- **Operator workflows tested on the real app**: a headless Linux suite
  (`integration_test/parking_workflow_test.dart`, CI job `linux-workflows`)
  covers sign-in, the cash shift with its reconciliation, check-in, check-out,
  pass payments, offline queueing with lost answers, and an operator kept out of
  an admin page. Only the network edge is faked.
- **Web booking protection in Ajustes**: lot admins set the captcha requirement
  and the hourly ceiling of the public booking page (`0103`) from the settings
  page. The captcha cannot be enabled in a build without `TURNSTILE_SITE_KEY`,
  nor when the server reports that it has no `TURNSTILE_SECRET_KEY`
  (`public-booking` answers a boolean to the new `captcha_status` action, never
  the key). A server that gives no answer, such as an older one, keeps the
  confirmation; turning it off is always possible. It saves online only
  and keeps the settings form's row version in step, so the next save of that
  form is not a false conflict.
- **Stop an assistant answer**: a "Detener respuesta" button shows while the
  report assistant is answering. A stopped question reads as stopped and can be
  retried, and text typed during an answer is kept instead of being cleared.

- **Admins hear about back-dated exits** (`0193`): when an operator records an
  exit dated more than 15 minutes before, the lot admins get one notice per
  operator and day that lists every exit (plate, amount, largest difference) and
  turns unread again when it grows. The exit is not blocked and its price does
  not change; the text is neutral because an offline exit that syncs late looks
  the same. A notice that grows now also arrives live, and the push dispatcher
  shortens a long one to fit the 4 KB of a push.
- **Admins hear about free exits by validation** (`0194`): when an operator
  closes a stay in 0 with merchant validations they applied themselves, the lot
  admins get one notice per operator and day with every plate, merchant and
  amount. Nothing is blocked. A validation applied by an admin, by another
  operator or on the merchant's page does not count.
- **A lost receipt survives leaving the page or restarting the app**: a charge
  without an answer is kept in an encrypted box, per user and lot, for 24 hours
  and at most 20. When the server says that the stay is closed, the check-out
  page shows "Revisa el cobro de {placa}" with a button that recovers the
  receipt; scanning its ticket does the same. An open stay is never charged
  again by it, nothing goes to the offline queue, and signing out deletes it. No
  exit photo or invoice data is stored.
- **What a first attempt stored is told** (`0194`): when a check-in without an
  answer is retried with other photos, bay or keys, the page says that the first
  one was saved, with its entry time, spot, keys and photos, that the later
  changes were not, and opens its ticket. A pass payment retried with another
  method says the recorded method and amount and offers its invoice. Another
  booth's entry or payment keeps the usual message.
- **Receipt of a monthly pass payment** (`0200`): collecting a pass shows its
  receipt, ready to print like the one of a check-out (PDF or thermal), with
  the plate, owner, period, method, payment number, time and who registered it.
  "Ver recibo" on each paid pass prints it again, and the notice of a payment
  that was already stored offers it too. It is no invoice and does not read as
  one; an online payment that the gateway voided says so in large letters.
- **Room for the monthly passes on a phone**: the totals take one line each and
  scroll away with the filters. With a large text the filters wait behind a
  button that shows how many are in use. "Limpiar filtros" now also empties the
  search field. Nothing moves on a desktop.
- **Large text on the operator screens**: at 1.5 and 2.0 times the text size the
  photo guide, the receipts, the monthly passes and the notifications bar no
  longer overflow on a 360x640 phone. The Linux workflows visit sign-in, home,
  shift, check-in, check-out, receipts, notifications and passes at three text
  sizes on a phone and a desktop, and fail on an overflow or a touch target
  under 48 dp.

### Security
- **A deleted or deactivated account stays out** (`0195`): deleting a user with
  history left an active profile, so an access token that was still valid kept
  working and the ghost counted as "another admin". Changing the name or the
  role of a deactivated user also reactivated it. Existing profiles without an
  account are deactivated by the migration. A deactivated admin no longer counts
  as the last admin of a lot, and two demotions at once cannot remove both.
- **Exports cannot run formulas**: a name typed on the public booking page, such
  as `=HYPERLINK(...)`, reached the CSV as a live formula. Every CSV export now
  writes such text with a leading apostrophe; numbers do not change.
- **A withdrawal cannot exceed the cash of the shift** (`0191`, `SEC-10`): the
  server refuses it for every role, with the expected cash the shift page and
  the close use, and two withdrawals at once cannot both take the same cash. The
  app shows what is available and refreshes the shift.
- **Free exits need an admin** (`0192`): only an admin of the lot closes a stay
  as `exempt`, or as `monthly_pass` without a pass valid at the exit time. The
  app disables both for operators and says why. An offline exit refused for this
  is parked with what to do; the vehicle stays open until it is closed again.
- **A pass no longer exposes another lot's customer** (`0184`): a lot admin
  could sell or re-point a pass to a vehicle id the lot never served, read the
  owner name, phone and notes registered elsewhere, and delete the pass. The
  vehicle must now be one the seller can already read; an unknown id and a
  vehicle of another lot get the same answer. Sales, edits and renewals made
  from the app do not change.
- **Wompi events cannot be re-split**: Wompi joins the signed values without a
  separator and the event itself names them, so one captured event could be
  presented as another transaction and credited to another payment. An event now
  counts by itself only if it is recent (10 minutes) and signs exactly Wompi's
  default list, with strict types. Any other signed event is looked up at Wompi
  by transaction id, and only Wompi's answer is applied. This needs
  `WOMPI_PRIVATE_KEY` in the `functions` service, which the reconcile job
  already uses.
- **Public booking no longer reveals parked vehicles** (`0182`): booking or
  joining the waitlist answers the same whether or not the plate is inside a
  lot. Staff reservations keep the precise error.
- **Checkout limited to the owner's web** (`SEC-06`): `payment-intent` and
  `pass-renewal-intent` no longer answer `*`. Only the origin of
  `PAYMENT_REDIRECT_BASE_URL`, or the list in the new `PUBLIC_ALLOWED_ORIGINS`,
  may start a payment from a browser; another origin gets 403 before any RPC or
  gateway call. The native app is not affected. When upgrading, run
  `docker compose up -d && docker compose restart api-gw functions`.
- **`ALLOWED_ORIGINS` now takes effect**: Envoy echoed any origin and overrode
  the staff allowlist. `admin-users`, `report-assistant` and the two checkout
  functions now answer their own CORS headers, and the functions router adds
  them to its own errors, so an expired session still reads as a 401. Check the
  value before upgrading if it is set: staff on an unlisted web address lose
  user management and the assistant. Empty keeps working from any origin.

### Fixed
- **Long PDF exports finish**: a report of 50 days, or a log of 50 records, no
  longer fit in one page and the export never ended. All the PDFs now flow over
  as many pages as they need.
- **An export of records says when it is partial**: it stops at the newest 2,000
  rows. The app and the PDF now say how many are missing, and a check-in during
  the export or the scroll no longer repeats a row.
- **The cash of the day matches the shift** (`0197`): the home card counted as
  cash the part of a stay that was paid online.
- **The dynamic pricing report keeps the past** (`0197`): the difference of each
  exit is stored with the tariffs of that moment, so a new tariff no longer
  rewrites old months and an inactive one no longer breaks the report. A year of
  50,000 stays went from 20 s (over the API limit) to 1.3 s. Exits before the
  migration are derived from their own locked rule, exact up to its rounding.
- **One desk reservation per plate** (`0196`): a repeated tap or retry held two
  places for one car. The app says that the plate already has one.
- **Waitlist offers and entries do not collide** (`0196`): an offer claimed in its
  last instant could expire after it was confirmed, and an entry could fail with
  a deadlock while the offer was closed. One lot with an error no longer stops
  the queue of the others.
- **The validation limit per stay holds** (`0196`) when two merchants validate at
  the same time.
- **Every outage alerts** (`0198`): a camera, barrier or hub only alerted the first
  time it went offline (and came back). The daily alert of a faulty bay sensor
  was never sent.
- **A lost charge gives its receipt back**: when the server had charged but the
  answer was lost, retrying with other choices (another method, or without the
  cash that was typed) only said that the exit was already registered. The desk
  now gets the stored receipt, with the amounts really paid, and shows it as
  soon as the car is opened again. An exit charged at another booth is still
  refused, and nothing is ever charged twice.
- **New plates can be registered offline from the first minute**: the
  categories of the site are cached after sign-in and after switching sites,
  in the background. Switching sites during a check-in replaces the categories
  on screen, and an answer that arrives late is never kept for the other site.
- **The change is always in sight**: typing the cash received scrolls the
  settlement to the change, which was below the fold on a 1280x900 screen.
- **Retrying a pass payment after collecting another one** no longer answers
  that the first one was already processed.
- **Offline edits stay in their lot**: a queued change of a category, tariff or
  vehicle replays in the lot where it was made, also after switching lots or
  signing in again, and never fills the cache of another lot. Before, an edit
  was shown as "deleted by someone else" and a delete was lost in silence. A
  merged settings edit keeps its lot too.
- **A queued delete is never dropped without a reason**: it counts as done only
  when the row is gone from its lot. If the user lost access to that lot, or the
  change comes from an older app that did not record it, it waits in the sync
  list with what to do next.
- **A vehicle edited by two people** shows the other person's values instead of
  saying that the vehicle was deleted.
- **The vehicle registry no longer offers "Delete"**, which always failed:
  vehicles are shared between lots and keep their history.
- **A second lot can be configured from the app** (`0188`): categories, tariffs
  and monthly passes created with a lot other than lot 1 active were refused,
  also for the platform admin, because the row was built for lot 1. The fix is in
  the database, so installed apps get it too.
- **Lot admins register vehicles from the registry** (`0189`): a new plate is
  saved, returned and ready for a pass before its first visit. A plate known only
  to other lots is still refused, without its owner or notes, and the app now
  says that it will show after a check-in or a reservation.
- **A pass cannot renew a pass of another lot** (`0190`): it silently blocked the
  automatic renewal of that lot.
- **Scheduled invoicing no longer fails in silence** (`0186`): a document that
  could not be issued notifies the lot admins once a day, without customer data
  or the database message. Numbering errors are grouped per lot and document
  type.
- **Wompi links end with their price**: the checkout link carries the payment
  intent's expiry (`expiration-time`, signed), so an old link should not start a
  payment at a frozen price. A payment that arrives anyway is still credited.
- **Vehicle search on a large registry** (`0185`): the list, its count and the
  pass picker use the `search_vehicles` RPC, which reaches the trigram indexes
  (200,000 vehicles: from 7 s to 13 ms per page). Same rows and same visibility;
  `%`, `_` and `*` typed in the box are now plain characters. Against a database
  without the migration the app uses the previous query.
- **SQL suite independent of the hour**: loyalty and merchant tests assumed a
  daytime clock and failed at night and between 06:00 and 08:40.
- **Assistant with an expired session** (`SEC-15`): `report-assistant` and
  `damage-compare` answer 401 `InvalidTokenError` when PostgREST rejects the
  caller's token, instead of 502 `AiUpstreamError`, and the app says that the
  session expired instead of "wrong username or PIN". So does every other call
  whose token PostgREST (`PGRST301`/`PGRST303`) or the functions router
  (`FUNCTIONS_VERIFY_JWT=true`) rejects; pages without a login say that the
  server is not available instead. A token that expires
  during an answer ends it instead of going to the model as a tool error.
- **Damage comparison that failed to run** no longer stays "running": the error
  is shown and it can be run again.
- **Pass cache and the vehicle filter** (`ARC-15`): reading the passes of one
  vehicle no longer removes the rest of the lot from the offline list, and the
  same read offline returns only that vehicle's passes.
- **Offline reads answer in about a second**: the Supabase SDK retried failed
  reads on top of the app's own retries, so each offline read took about 12 s
  to fall back to the local cache and held up the receipt of a queued check-out.
- **The shift page shows cash collected elsewhere**: a pass paid in cash was
  missing from the expected cash until a manual refresh, so the drawer looked
  over at closing time.
- **Simultaneous writes to local storage are no longer lost**: when two parts of
  the app opened the same encrypted box at once, the second replaced the file
  under the first, whose write (a cached answer or a queued movement) failed.
- **The active site survives an offline restart**: it was saved but not read
  back at boot, so an app started offline did not know its site and an admin
  lost their role until the network returned.
- **Offline entry receipts** say the entry is saved, not the exit.
- **Retrying a check-in or check-out returns the original**: when the server
  saved it but the answer was lost and the device could not queue it, the
  operator's retry now sends the same idempotency key and gets the first
  receipt or session instead of "already closed" or "already inside". A
  movement that is already queued keeps its key when it is sent again, also
  from a reopened page, and is not queued twice. Any changed field (method,
  discount, plate, spot, photos...) is a new attempt. A check-in retry counts
  as such for ten minutes, so a car that returns is never taken for one.
- **Switching sites during a check-in or check-out**: the movement stays in the
  site where it was confirmed, both when it is queued and when evidence is still
  uploading.
- **An invoice that was not issued is no longer hidden**: after a check-out or a
  pass payment, the operator now sees that the payment is saved, why there is no
  electronic invoice, what to do next and the customer data that was typed, with
  a retry that sends the same data and cannot create two documents. A lost
  answer says that the invoice could not be confirmed, not that it was not
  issued. If the payment already had a POS document without the customer, it says
  so. Offline, with invoicing off or for a sale that takes no document it stays
  silent, unless customer data was typed. The notice is never printed.
- **Cancelling "Emitir factura electrónica" in the vehicle history** issued a POS
  document without customer data; now it issues nothing.
- **A pass payment that was rejected** no longer asks the server for its invoice,
  and the pass payment dialog scrolls when the customer form is open.
- **A saved check-in or pass payment is never shown as an error** because the
  list could not be refreshed afterwards: the success and the new session stay
  on screen and the error is reported.
- **Unexpected errors reach `client_error_reports`**: errors handed to
  `addError` were lost, and a check-in, check-out, sign-in, dashboard or report
  section that broke for an unexpected reason only showed a generic message or
  an empty value. They are now reported; what the user sees does not change.
  Expected failures are not reported, and a message that could carry a plate, a
  path or a row is replaced by the type of the error.
- **A stay keeps its own category** (`0178`): a session stores the category it
  entered with, so an edit or a check-in at another lot no longer changes the
  price, the capacity or the past reports of this one. An admin correction in
  the session's own lot still applies to the open session, never to closed
  ones. Existing sessions are filled in on upgrade, and a parked car never
  moves to a category without a tariff; the migration locks
  `parking_sessions` while it runs (about 8 s with 200k sessions).
- **Late reservations keep their place** (`0178`): walk-ins and price rules now
  count a hold until the end of its grace window, like the booking page. The
  home capacity, the occupancy and the space board count it too, so no screen
  offers a place that check-in rejects.
- **Check-out dialog with an online payment**: a discount above what is left to
  collect is explained before sending it, and a lost ticket shows what the desk
  really collects (the fee less the online payment, nothing inside the exit
  window) with the right change.
- **Online payment charges the desk amount** (`0179`): price rules, merchant
  benefits and rewards are included, so a fully validated stay is no longer
  charged online. A merchant that validates after an online payment is billed
  only for what was left to pay. Payments already started settle as before.
- **Price rules on long stays** (`0179`): a base of 180,000 with a 20 % rule
  overflowed and the car could not be checked out.
- **Check-in and check-out guards** (`0180`): entries more than 7 days old are
  rejected with a clear message (a device clock at 1970 opened a stay that
  could not be closed), a discount cannot exceed what the desk still collects on
  a session paid online, a retry sent while the first call is running gets the
  same answer, and revoking an agreement during a check-out no longer undoes the
  benefit just applied.
- **Online payments** (`0181`): a payment whose webhook was lost is recovered
  even after its intent expired (24 h window, rotating so abandoned intents do
  not block others); a void that arrives before its approval no longer credits
  the payment; voiding one of two payments recomputes the grace window, so the
  stay does not close underpaid; paying the same debt twice asks a lot admin to
  review the excess. Wompi's late webhook retries (up to 48 h) are no longer
  refused: they are confirmed at Wompi first. The grace window starts when the
  customer paid, not when the payment was credited, so a payment recovered hours
  later no longer lets the stay leave at the old price. A payment declined first
  and approved on a second attempt with the same reference is recovered too.
- **Invoicing** (`0182`): the scheduled issuance no longer creates a new
  document after a credit note; reissuing stays a manual action.
- **LPR gate** (`0182`): the monthly pass is checked on the lot's business day
  instead of the Bogota day.
- **Platform admin in any lot** (`0182`): offline replays and gate confirmations
  no longer fail with `LotRequiredError` in a lot without membership.
- **AI quota** (`0183`): a session that expires during an answer no longer keeps
  60000 tokens reserved all day. Damage comparisons that cannot start give the
  reservation back, and failed ones count the tokens they spent.
- **Manual barrier openings are idempotent** (`0177`): retrying after a lost
  answer no longer opens the barrier a second time once the first command ran.
  The retry shows what happened to the first opening (already opened, expired,
  rejected), without another admin alert or use of the hourly limit, and the
  next request opens anew. An overdue command no longer blocks the next opening
  until the expiry job runs, and two operators asking at the same moment no
  longer create two commands.
- **Check-out races**: a list search, page or refresh that overlaps a
  check-out no longer leaves it "in progress", re-announces the previous
  receipt, releases the double-charge guard, mixes pages of two queries or
  shows the closed car again; the "inside" total follows the refreshed list.
- **Check-out without a loaded list**: a plate search made while the list is
  loading (or after it failed) is no longer lost, a scanned car can be charged
  and its result is always announced, and a reload neither shows an older
  answer nor releases the double-charge guard.
- **Receipt after payment**: exit photos over the limits, or any unexpected
  upload/fiscal error, no longer hide the receipt of a paid check-out, and the
  photo upload reference is never reused by another session.
- **Saved actions reported as failed**: a committed write now reports success
  first and refreshes the list as best effort, so a dropped connection after
  the write no longer invites the operator to repeat it (loyalty, invoicing,
  vehicles, tariffs, categories, users, waitlist, barrier, LPR inbox,
  anomalies, shifts and bay alerts).
- **Double taps and pull to refresh**: non-idempotent writes run one at a time
  through `SingleFlight`, whose guard survives a refresh of the state (credit
  notes, point adjustments, passes, reservations, merchants, lots, pricing
  rules, device keys, barrier openings, online payments and map bays).
- **Late answers**: searches, filters, pages and polls drop answers older than
  the last request or write (records, vehicles, invoicing, audit, anomalies,
  reports, feedback, price quotes, settlements, shifts, vehicle history,
  public waitlist and online payments).
- **Active lot**: a lot picked while a creation or a reload ran stays active on
  screen, matching the `x-lot-id` that requests carry.
- **Report assistant and pass list (`ARC-14`)**: cancelling, clearing the chat
  or leaving the page during a question stops listening to its stream, so no
  late answer lands and the next question works at once; the response is closed
  right away instead of at its next event. A question whose stream ends or
  breaks without an answer fails with a retry instead of loading forever, a
  successful retry clears the old error, and accented characters split between
  two network chunks are no longer garbled. After a write the
  monthly passes keep their order and vehicle filter, and the plates and prices
  are refreshed with them.
- **Activity log errors**: a page or an export that fails again with the same
  error, during a reload or while the list itself failed is announced once per
  attempt instead of silently, and an old error does not survive a new filter.
- **Partial rollbacks**: a failed move of a bay or a failed "mark as read" only
  reverts itself. Barrier and gate polls no longer repeat the last error.

### Changed
- **Check-out flow (`ARC-04`)**: `CheckOutFlowCubit` owns the preview,
  agreements, payment, exit photos, fiscal document and receipt links behind a
  sealed state; `CheckOutPage` only renders and opens dialogs. A receipt that
  completes while the next car is being charged waits for that settlement
  instead of opening on top of it.
- **Agreement idempotency key (`ARC-05`)**: `CheckOutFlowCubit` holds the key
  of the merchant validation being applied and `MerchantRepositoryImpl` is
  stateless; a cancelled settlement no longer leaves its key behind.
- **Home widget decomposition (`ARC-11`)**: `trend_card`, `setup_checklist_card`,
  `slot_cell`, `session_sheet` and `slot_board_view` now render through small
  private widgets with build methods under 20 lines; behavior unchanged.

### Added
- **ONNX plate detector (`EDG-01`)**: optional `onnx_detector.py` adapter with
  SHA-256 pinning, RGB letterbox, score threshold, NMS and p95 latency ring
  buffer; wired when `DetectorConfig.engine` points to `.onnx`, optional
  `[onnx]` extra and docs updated.

### Fixed
- **Idempotency keys bound to their payload (`SEC-13`)**: reusing a key with
  other data raises `IdempotencyKeyReusedError` instead of silently returning
  the first response (`0174`–`0176`: shift money, desk money, check-in and
  check-out). Rows stored before the change still replay, and what an offline
  replay may change (client times, lot, evidence) is not compared.
- **Barrier same-second commands (`EDG-05`)**: the device gateway bumps a
  command's signed `issued_at` when it would collide with the device's
  high-water mark, drops commands whose bumped timestamp passes `expires_at`,
  and documents the behavior in `docs/barrier-control.md`.

### Added
- **Public evidence phases (`SEC-08`)**: `public-evidence` returns a tolerant
  `phase` (`entry` default / `exit`), `EvidenceMedia` carries `EvidencePhase`,
  and the public page groups photos under entry/exit headings when both exist.

### Added
- **Platform-only error code**: `require_platform_admin()` now raises
  `PlatformAdminRequiredError` (`0173`), mapped to a specific localized
  message (`SEC-05`).
- **Isolated second compose stack**: container names use `CONTAINER_PREFIX`
  (default `supabase`), Studio port is overridable, and the realtime network
  alias keeps Envoy/Kong addressing stable (`OPS-01`).

### Fixed
- **Public booking estimate race**: `PublicBookingCubit.load` now invalidates
  in-flight estimate requests, so a slow response from the previous
  availability cannot reappear after a reload; the estimate itself renders in
  a tonal card with an `IconTile`.

### Added
- **Price estimate in the public booking form** (`0170`, SEC-09): choosing a
  vehicle and a duration shows what the stay would cost if it started now,
  with night/daily tariffs and dynamic pricing. A failed call hides it and
  never blocks the booking.
- **Business time zone in Ajustes** (`0171`, I18N-03): lot admins pick the
  zone (their country's first). The server rejects unknown names
  (`InvalidTimezoneError`) and the change asks for confirmation.
- **Low-rating alert** (`0169`): a survey answer of 1 to 3 stars notifies the
  admins of that lot and opens the satisfaction report.

### Fixed
- **WhatsApp messages without a dial code** (`0168`, I18N-01): reservation,
  reminder, cancellation and waitlist messages were queued with the national
  number, which Meta cannot deliver. A trigger on `whatsapp_messages` adds the
  lot's dial code for every producer; the per-recipient ceiling now counts
  both forms as one number.
- **Hidden settings conflicts**: country, online payment and pass renewal
  fields had no entry in the conflict catalog, so the resolution dialog
  dropped them silently.
- **Notification labels**: waitlist, cash anomaly, invoicing, device and bay
  alerts showed the generic "Aviso"; the filter listed "Lista de espera"
  twice, each matching half of the events.
- **Roles and lots of new accounts** (`0172`): GoTrue writes `app_metadata`
  after inserting the user, so on a fresh install the first admin was neither
  platform admin nor lot admin, and a user created for another lot also got
  into lot 1. `supabase/tests/bootstrap_admin.sh` checks it with a real GoTrue.
- **Web login no longer freezes** (SEC-14): the browser has no isolates, so the
  offline PIN hash ran in one block; it now works in 12 ms slices with the same
  output and cost.
- **CI reaches the tests again**: `flutter analyze` failed on SDK deprecation
  infos before any test ran; only errors and warnings are fatal now. CI also
  runs on `develop`.
- **LPR edge**: the heartbeat reports the measured detector p95 (EDG-02) and
  `Retry-After` is honoured as an HTTP date too (EDG-03).
- CI pins PlatformIO 6.2.0 (OPS-07).

## [Unreleased] — 2026-12-09 (security and reliability hardening)

### Security
- **Staff CORS allowlist and Web Push keys reach the functions container**:
  `ALLOWED_ORIGINS` and `VAPID_*` are forwarded by compose and documented
  (empty `ALLOWED_ORIGINS` keeps `*` with a warning).
- **Offline unlock attempts survive restarts**: a wrong PIN on the lock screen
  increments a counter stored with the PBKDF2 verifier and erases it after five
  failures, so offline brute force is bounded across app restarts.

### Changed
- **Home holds go through a cubit**: `SpotHoldsCubit` releases the reservation
  behind a hold on the space board; home presentation no longer imports
  `ReservationRepository` (ARC-01).
- **Check-in and check-out presentation use cases**: `PlateMemoryService`,
  `KnownPlates`, `CheckInHolds`, `CheckOutPreferences`, `DeskOptionsService`
  and `FiscalConfigLoader` replace repository and `serviceLocator` lookups in
  check-in, check-out and loyalty presentation; evidence opens through an
  injected launcher and `PlateImageCapture`/`LoyaltyChoice` live in
  `domain/ports` and `domain/entities` (ARC-02).
- **Presentation no longer imports repositories or `serviceLocator`**: every
  feature now goes through application use cases/cubits (evidence loader,
  feedback/evidence link resolvers, vehicle-history actions, monthly-pass
  actions, notifications web push, LPR gate cubits, receipt printing adapters,
  spot map summary); `knownViolations` in the architecture guard is empty
  (ARC-03).
- **UI refresh**: vivid M3 palette with filled rounded inputs, flat white cards
  and a hairline app bar; gradient primary actions and tinted icon tiles on the
  home dashboard; richer login brand panel and elevated form card; filled
  status pills; tonal empty-state icons; branded sidebar mark; scrollable
  sidebar footer on short windows (UI-20); 48 dp search actions (UI-02);
  shared `PlateGate` (UI-04); exit-photo thumbnails with 48 dp remove
  (UI-11); "N libres" bay group headers (UI-18); online-payment helper text
  (UI-13); reactive unsaved-changes indicator (UI-14); shift-history empty
  CTAs (UI-15); centralized layout/icon tokens (UI-09, UI-16) and UI-kit
  dense-row docs (UI-17); shared `KpiHeader`/`IconTile` in core widgets
  (UI-08), long-stay warning drawn inside `SpotCellView` (UI-10) and a single
  keyboard-first/Enter contract for plate and search fields (UI-03).
- **Second UI pass**: greeting avatar, tinted occupancy hero card, plate badges
  on check-out rows, highlighted fare totals, styled payment chips, elevated
  check-in form/sessions and submit bar, gradient public booking/feedback
  heroes with success/cancel badges, and gradient `DialogHeader`/`IconTile`
  accents.
- **Third UI pass**: shared pill `chipTheme` across filters/choices,
  gradient `MetricCard` icon tiles, polished public booking categories,
  duration chips, forecast/lookup/no-space cards, notification tiles and
  bottom navigation count pills; check-out settlement gets a dialog header
  and 52 dp primary action, receipt summaries get a compact success badge.
- **Fourth UI pass**: soft primary-tinted canvas behind white cards, larger
  halo empty/error illustrations, selected sidebar/drawer pills with tonal
  gradients and a gradient expected-cash hero in the open shift.
- **Phone settlement bottom sheet**: below 600 dp the check-out payment flow
  opens as a scrollable modal bottom sheet with a sticky Cancel / `Cobrar $X`
  bar; wider screens keep the centered dialog (UI-12).
- **Fifth UI pass**: branded gradient splash with elevated logo card and
  loading state; idle-lock screen gets a tonal gradient backdrop, elevated
  card, gradient lock badge and 52 dp unlock CTA.
- **Sixth UI pass**: `IconTile` leading icons in preferences and contact rows,
  gradient logo/brand tiles in contact and evidence headers, and a clearer
  waitlist card header with card surface consistency.
- **Seventh UI pass**: About page links/app icon/developer avatars use tonal
  tiles and the hero logo gets elevation; feedback outcomes/notices use halo
  badges; language and theme sheets highlight the active row.
- **Settings section cards**: identity, emergency, spaces, evidence, messaging,
  online payments, pass renewal, preferences and legal blocks now render as
  individual cards with headers; the online grace/min fields stack on narrow
  widths.
- **Gate/booking polish**: barrier cards use a tonal direction icon tile,
  LPR event cards wrap the plate in a tonal badge (tertiary when blocked) and
  the booking form title uses `IconTile`.
- **Gate settings cards**: mode, confidence thresholds/steppers, category/user
  assignment and camera directions now live in separate cards, with a full
  width 52 dp save button.
- **Barrier/anomaly sheets**: barrier config groups rules and timing steppers
  into cards with `DialogHeader` and 52 dp save; barrier history and manual-open
  dialog use `DialogHeader`/`IconTile`; anomaly thresholds group switches and
  numeric fields into cards with a 52 dp save CTA.
- **Devices and metrics**: device cards use kind `IconTile` tiles, key/rename
  dialogs use `DialogHeader` with 52 dp actions, event history sheet gets a
  header/icon rows; primary `MetricCard`s get a subtle tonal gradient and
  accent border across dashboards/reports.
- **Evidence/receipt polish**: public evidence and vehicle history plates get
  tonal badges, video/print rows use `IconTile`; the receipt print sheet gets
  `DialogHeader` and a 52 dp system-print CTA.
- **Users/vehicles lists**: user rows are cards with tonal rounded initials
  tiles and the reset-PIN dialog uses `DialogHeader` + 52 dp save; vehicle rows
  use `IconTile` leading icons.
- **Monthly passes/payments**: pending payment and pass rows are cards with
  tonal icon tile/count pill; public policies logo tile uses gradient; online
  pay panel header uses `IconTile`.
- **Confirmation/name/member dialogs**: `ConfirmDialog`, `NameDialog` and
  `LotMembersDialog` use the shared `DialogHeader`; name dialog save is 52 dp
  and member rows show a person `IconTile`.
- **LPR/anomaly/diagnostics polish**: LPR confirm and anomaly resolve dialogs
  use `DialogHeader` with 52 dp primary actions; diagnostics WhatsApp/error
  rows use rounded tonal icon tiles.
- **Diagnostics/pay-online polish**: diagnostics health banner uses a tonal
  gradient hero with icon badge; the public pay-online card uses a tonal
  gradient surface and 52 dp CTA.
- **Reports polish**: revenue-by-day chart sits on an elevated bordered card;
  hourly traffic peak row uses a tonal icon tile.
- **Vehicle history notes**: notes card gets a tonal gradient surface, accent
  border and sticky-note icon header.
- **Logout pending-sync dialog**: uses `DialogHeader` and a 52 dp confirm CTA.
### Changed
- **Stricter lints**: `cancel_subscriptions`, `close_sinks` and
  `discarded_futures` are enabled; fire-and-forget UI effects are explicit
  `unawaited(...)` and stream controllers/subscriptions are closed.
- **Architecture guard test**: `test/architecture/layer_rules_test.dart`
  enforces the dependency rule; the 44 remaining violations are tracked in
  `knownViolations` with their ARC-01/02/03 task.

### Security
- **Hive boxes are encrypted at rest**: the outbox (plates and amounts),
  cached sessions, vehicles, passes, settings and notifications use
  `HiveAesCipher` with a key in the platform secret store; existing plain boxes
  migrate in place without losing entries. A wrong key fails closed instead of
  recreating an empty box; an insecure web origin falls back to plain boxes
  and logs it.
- **A retried "open shift" no longer fails**: `open_shift` takes an
  idempotency key like the other shift writers, so a lost response returns the
  shift that was opened instead of `ShiftAlreadyOpenError`; the cubit reuses
  the key per attempt.
- **Monthly-pass mutations are single-flight**: a double tap on create,
  update, renew or delete now runs once (the in-progress guard moved into the
  shared submit helper).

- **Function lockdown** (`0149`): every `SECURITY DEFINER` function in `public`
  is closed to `anon` except a 29-entry allowlist; internal jobs/purges and
  idempotency helpers run only as `postgres`/`service_role`; default
  privileges are closed, so new functions need an explicit grant. A SQL test
  fails on any anon-executable definer outside the allowlist.
- Sign-up can no longer rebind an existing username (`0142`,
  `UsernameTakenError`); `DISABLE_SIGNUP=true` by default and
  `check-secrets.sh` fails when it is off.
- Per-account PIN lockout hook (`0143`, 5 failures / 15 min); Envoy overwrites
  `X-Forwarded-For` (`ENVOY_XFF_TRUSTED_HOPS`, set 1 behind a proxy).
- Vehicles and `vehicle_history` are lot-scoped for non-admins (`0144`).
- WhatsApp enqueue: template allowlist and per-user/per-recipient limits
  (`0146`); public booking per-phone and per-category limits (`0147`).
- Public evidence by random per-session token (`0148`, `/evidence?t=`), with
  per-IP rate limit in `public-evidence`; legacy id+plate path kept.
- Wompi: required signed properties and 10-minute timestamp window; VOIDED
  only for the paying transaction, second approval recorded in
  `payment_duplicate_charges` and notified to admins, atomic first approval
  (`0150`).
- `admin-users`: role validation, required `lot_id`, lot check on PIN reset;
  service-key checks fail closed; staff CORS allowlist (`ALLOWED_ORIGINS`).
- `migrate.sh` revokes `supabase_admin` from `postgres` after migrating; the
  functions container no longer gets `SUPABASE_DB_URL`.

### Changed
- **Shared UI building blocks**: `ErrorBanner` replaces the booking and
  feedback copies, `ErrorState.compact` replaces the bespoke occupancy failure,
  and `CopyableCode` is the one large-code-with-copy widget (booking
  confirmation uses it). No visual change.
- **Coverage ratchet raised**: floors to 80 global, 63 domain and 51
  infrastructure (measured 80.2 / 63.8 / 51.2).

- **Platform admin vs lot admin** (`0153`–`0156`): `users.is_platform_admin`
  grants install-wide rights (lots, diagnostics, error reports, firmware,
  cross-lot reports and vehicle history); a lot admin only administers lots
  where `lot_members.role = 'admin'`. Existing `role='admin'` users are
  migrated to platform admins. `users.role` no longer grants anything.
  Audit log and WhatsApp lists are lot-filtered for lot admins. Deploy the
  migrations before the app; platform admins must sign in again to see
  `/lots` and `/diagnostics`.
- **Vehicle blacklist is platform-only** (`0158`): vehicles are global, so
  `update_vehicle_flags(p_blacklisted)` needs `require_platform_admin()`; notes
  and owner fields stay open to lot staff. A guard trigger refuses any direct
  PostgREST change of `vehicles.is_blacklisted` (UPDATE or INSERT). The app
  shows the block/unblock action to platform admins only.
- **The app follows the role in the active lot**: `EffectiveRoleCubit`
  (platform admin = admin everywhere, else the `lot_members.role` from
  `my_lots`) drives the route guards, the shell destinations and the
  role-gated widgets; switching lot re-runs the redirect and leaves admin-only
  routes. The role is cached with the lot selection per user for an offline
  cold start; before the lots load the UI is the operator one.
- **Country and currency per lot** (`0161`, `0162`): country `CO`/`US`/`BR`
  and currency `COP`/`USD`/`BRL` (`R$ 1.234,56`); the currency is locked
  once the lot has monetary history (`CurrencyLockedError`); Wompi and DIAN
  invoicing only for Colombia/COP; phone and plate rules follow the country.
- Platform admins see every active lot in the lot switcher and can work in
  lots they are not a member of (`0160`).
- Public feedback links use the per-session token (`/feedback?t=`, `0157`);
  the id+plate path stays for printed receipts.
- Outbox entries without an owner (pre-2026-12-09) go to dead letter
  (`LegacyOwnerUnknown`); the sheet has a Retry action.
- CI: `permissions: contents: read`, actions pinned by SHA, Flutter
  3.51.0-0.1.pre, new `edge-lpr` and `device-core` jobs.

### Fixed
- **A currency change reset every money threshold**: the cash-anomaly
  `shortage_min_amount`/`adjustment_min_amount` kept their COP values after a
  switch to USD or BRL, so the shortage rule went silent; a trigger now
  restores the new unit's defaults.
- Outbox: no hot retry loop on past due dates, rerun when flushed mid-drain,
  FIFO per aggregate, entries scoped to the user who queued them; logout warns
  about pending changes.
- Lock screen: silent PIN check (no redirect to `/login`), offline unlock via
  a local PBKDF2 verifier, user reset on session change; offline logout always
  signs out; push token unregistered on logout and started after restore;
  deep links survive login (`?from=`).
- Idempotency keys for cash movements, shift close/adjust, desk merchant
  validations and pass payments (`0151`, `0152`); double-submit guards in the
  check-in, check-out and shift cubits.
- `BuildContext` across async gaps, UTC `taken_at`, barrier save order and poll
  overlap, Storage upload timeout, damage-comparison port.
- LPR edge: real `--config` run loop with `sd_notify`, retryable 401/403/429,
  bounded backoff, total VLM parsing, threaded capture, wall-clock outbox,
  fallback boxes not tracked, seq adoption guards, redacted logging, hardened
  unit.
- Device core: no NVS write per request, fail-closed storage errors, monotonic
  `adopt()`, barrier command verifier (Ed25519 port, replay high-water,
  `max_open_s`, test key refused in release).

Older entries (2026-11 and earlier, database migration history, verification snapshot) are in [`docs/archive/CHANGELOG-2026-11-and-earlier.md`](docs/archive/CHANGELOG-2026-11-and-earlier.md).
