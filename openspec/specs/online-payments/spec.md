# online-payments Specification

## Purpose
TBD - created by archiving change add-online-payments. Update Purpose after archive.
## Requirements
### Requirement: Online payment is opt-in and inert without credentials
The system SHALL offer online payment only for a lot whose `parking_settings.online_payments_enabled` is true and whose currency is COP. WHEN the payment gateway credentials or the redirect base URL are not configured in the Edge Function environment, THE SYSTEM SHALL answer `PaymentsNotConfiguredError` without touching the database, and every other feature SHALL behave as before. The system SHALL NOT allow `online_payments_enabled` to be true for a lot whose currency is not COP.

#### Scenario: Keys absent
- **WHEN** a customer asks `payment-intent` for a checkout and no `WOMPI_*` variable is set
- **THEN** the function answers 503 `PaymentsNotConfiguredError` and no intent is created

#### Scenario: Lot switch off
- **WHEN** a customer requests an intent for a session of a lot with `online_payments_enabled = false`
- **THEN** the system raises `OnlinePaymentsDisabledError` and creates nothing

#### Scenario: USD lot cannot enable the feature
- **WHEN** a lot admin sets `online_payments_enabled = true` on a lot whose currency is `USD`
- **THEN** the update is rejected by the check constraint and the setting stays false

### Requirement: Payment intents are priced by the server
WHEN a customer requests an online payment for an open session with the session id and the vehicle plate, THE SYSTEM SHALL compute the amount due on the server from the amount the stay owes at the desk (`fare_quote`: fare, price rule, merchant benefits and loyalty reward) minus what was already paid online, store it as an integer in minor units in `payment_intents.amount`, and return a pending intent. The system SHALL NOT accept an amount from the client. IF the session id or the plate is wrong, THEN the system SHALL answer `SessionNotFoundError` for both cases. IF the session is closed, THEN the system SHALL raise `SessionAlreadyClosedError`. IF nothing is due, THEN the system SHALL raise `NothingToPayError`. IF the amount is below `online_payment_min_amount`, THEN the system SHALL raise `AmountTooLowError`. IF the session has had five intents in the last hour, THEN the system SHALL raise `PaymentThrottledError`.

#### Scenario: Intent for an open session
- **WHEN** a customer with the right plate requests an intent for a stay whose fare is 6000
- **THEN** a `pending` intent with amount 6000, currency COP, a unique reference and an expiry is returned

#### Scenario: Same amount as the desk
- **WHEN** a stay of base 10000 has a 12000 bps price rule, a 50% merchant validation and a 2000 reward
- **THEN** the intent, the check-out preview and the public page all show 4000

#### Scenario: Fully validated stay
- **WHEN** a merchant validated 100% of the stay
- **THEN** the system raises `NothingToPayError` and only the merchant is billed

#### Scenario: Intent created at an earlier price
- **WHEN** an approved event arrives for an intent whose amount no longer matches the current quote
- **THEN** the intent settles for its own stored amount

#### Scenario: Pending intent is reused
- **WHEN** the same customer requests again while a pending intent with the same amount exists
- **THEN** the same intent is returned and no second row is created

#### Scenario: Wrong plate
- **WHEN** the plate does not belong to the session
- **THEN** the system raises `SessionNotFoundError`, identical to an unknown session

#### Scenario: Nothing due
- **WHEN** the vehicle has an active monthly pass and the fare is zero
- **THEN** the system raises `NothingToPayError`

#### Scenario: Throttle
- **WHEN** a sixth intent is requested for the same session within one hour
- **THEN** the system raises `PaymentThrottledError`

#### Scenario: Anonymous callers cannot call the intent RPC directly
- **WHEN** a client holding only the anon key calls `create_session_payment_intent`
- **THEN** Postgres denies the call with insufficient privilege

### Requirement: Checkout links expire with their intent
THE SYSTEM SHALL send the intent's expiry to Wompi as `expiration-time` (UTC, ISO 8601) and SHALL include it in the integrity signature after the currency. A payment approved after the expiry SHALL still be credited.

#### Scenario: Signed expiry
- **WHEN** a checkout link is created for an intent that expires at 12:30 UTC
- **THEN** the link carries that time and its signature covers reference, amount, currency, that same text and the secret

### Requirement: Confirmation only by a verified webhook
The system SHALL mark an intent as paid only when the `payment-webhook` Edge Function receives an event whose checksum verifies against `WOMPI_EVENTS_SECRET` and passes it to `apply_payment_event`. The system SHALL NOT change an intent or a session because of a browser redirect. IF the checksum is invalid, THEN the function SHALL answer 401 `InvalidSignatureError` and write nothing. IF the events secret is not configured, THEN the function SHALL answer 503 with `configured: false`.

The system SHALL apply an event on its signature alone only when its timestamp is within ten minutes of now, its signed properties are exactly `transaction.id`, `transaction.status` and `transaction.amount_in_cents` in that order, its status is one of the gateway's known values and its amount and timestamp are integers. WHEN any other correctly signed event arrives, up to 48 hours old, THE SYSTEM SHALL look up the transaction at the gateway by its id and SHALL apply only the gateway's answer, and only if its id, reference, amount and currency equal the event's. IF they differ or the gateway does not know the transaction, THEN the function SHALL answer 200, apply nothing and log `not_confirmed` without personal data. IF the gateway cannot answer, THEN the function SHALL answer 500. IF the event is older than 48 hours or more than ten minutes in the future, THEN the function SHALL answer 401. An event rejected with 401 SHALL NOT cause a gateway call.

#### Scenario: Valid approved event
- **WHEN** a correctly signed `APPROVED` event arrives for a pending intent with matching amount and currency
- **THEN** the intent becomes `approved`, the session's `online_paid_amount` increases by the amount, `online_paid_at` is stamped and the lot's members receive an `online_payment` notification

#### Scenario: Forged event
- **WHEN** an event arrives with a wrong checksum
- **THEN** the function answers 401 `InvalidSignatureError` and no row changes

#### Scenario: Late retry of the gateway
- **WHEN** a correctly signed event arrives three hours after its timestamp and the gateway confirms the same transaction
- **THEN** the gateway's answer is applied

#### Scenario: Signed characters read as another transaction
- **WHEN** a genuine event is sent again with other signed properties, so that the same characters give a new transaction id or another reference
- **THEN** the gateway lookup does not confirm it and nothing is applied

#### Scenario: Gateway lookup fails
- **WHEN** a late event arrives and the gateway times out or answers with an error
- **THEN** the function answers 500 and writes nothing

#### Scenario: Redirect alone proves nothing
- **WHEN** a customer opens the return URL with a reference whose webhook has not arrived
- **THEN** `payment_intent_status` reports `pending` and the session is not marked as paid

#### Scenario: Amount mismatch
- **WHEN** a signed event carries an amount different from the intent's amount
- **THEN** the event is stored with outcome `mismatch`, nothing is marked paid and lot admins receive an `online_payment_review` notification

### Requirement: Gateway events are idempotent
The system SHALL store each gateway event once per `(gateway, gateway_transaction_id, gateway_status)` and SHALL ignore a repeated event without changing any other row. The system SHALL NOT downgrade an `approved` intent to `declined` or `error`.

#### Scenario: Duplicate delivery
- **WHEN** the same approved event is delivered twice
- **THEN** the second call returns `duplicate = true` and `online_paid_amount` is increased only once

#### Scenario: Late decline
- **WHEN** a `DECLINED` event arrives after an `APPROVED` event for the same intent
- **THEN** the intent stays `approved`

#### Scenario: Unknown reference
- **WHEN** a signed event references an unknown intent
- **THEN** the event is stored with outcome `unknown_reference`, the function answers 200 and nothing else changes

### Requirement: Late and voided payments are surfaced
WHEN an approved event arrives for a session that is already closed, THE SYSTEM SHALL record outcome `late_closed`, leave the session untouched and notify lot admins with `online_payment_review`. WHEN a `VOIDED` event arrives, THE SYSTEM SHALL mark the intent `voided`, reduce the open session's `online_paid_amount` (never below zero) and notify lot admins. WHEN an approved event arrives for an `expired` intent, THE SYSTEM SHALL still apply it.

WHEN a payment is voided and others remain, THE SYSTEM SHALL recompute `online_paid_at` as the payment time of the latest remaining payment that still leaves the stay fully paid, or null. IF a `VOIDED` event for the same gateway transaction was received before its `APPROVED` event, THEN THE SYSTEM SHALL NOT settle the payment, SHALL record outcome `voided_first` and SHALL notify lot admins with `online_payment_review`. WHEN a further approved intent takes the payments of an open session above its fare, THE SYSTEM SHALL credit it and notify lot admins with `online_payment_review`.

#### Scenario: Approved after check-out
- **WHEN** the webhook approves a payment after the operator closed the session
- **THEN** the intent is `approved`, the session is unchanged and an `online_payment_review` notification exists

#### Scenario: Voided payment
- **WHEN** a `VOIDED` event arrives for an approved intent of an open session
- **THEN** the session's `online_paid_amount` drops by that amount and admins are notified

#### Scenario: Approved after expiry
- **WHEN** an intent expired and its approval then arrives
- **THEN** the payment is applied to the open session

#### Scenario: Void received before the approval
- **WHEN** the `VOIDED` event of a transaction arrives, and then its `APPROVED` event
- **THEN** the session's `online_paid_amount` does not change and admins are asked to review it

#### Scenario: One of two payments is voided
- **WHEN** a stay was paid with two intents and either one is voided
- **THEN** the remaining payment opens no grace window it did not cover, and the desk collects the difference

#### Scenario: Same debt paid twice
- **WHEN** two intents for the same amount due are both approved
- **THEN** both are credited and admins get an `online_payment_review` notification with the excess

### Requirement: Lost webhooks are reconciled
WHEN the scheduled job calls `payments-reconcile` with the service role key, THE SYSTEM SHALL look up `pending`, `expired`, `declined` and `error` intents created between ten minutes and 24 hours ago at the gateway, at most 50 per run and the least recently looked up first, and apply the final results of that reference through the same idempotent path. WHEN several transactions share the reference, THE SYSTEM SHALL apply the approved one first and SHALL ignore declined or failed ones while another is approved or pending. The function SHALL answer 403 to any other caller and `configured: false` when credentials are absent.

#### Scenario: Approved at the gateway but webhook lost
- **WHEN** a pending intent is older than ten minutes and the gateway reports it approved
- **THEN** the reconcile call applies it and the session shows the online payment

#### Scenario: Webhook lost and intent expired
- **WHEN** the intent expired before the reconcile job ran and the gateway reports it approved
- **THEN** the reconcile call still applies it

#### Scenario: Approved on the second attempt
- **WHEN** an intent was declined, the customer paid again with the same reference and that webhook was lost
- **THEN** the reconcile call applies the approved transaction

#### Scenario: Many abandoned intents
- **WHEN** more than 50 abandoned intents are eligible
- **THEN** successive runs take different intents until every one was looked up

#### Scenario: Wrong caller
- **WHEN** a request to `payments-reconcile` carries the anon key
- **THEN** the function answers 403

### Requirement: Exit grace window
The system SHALL store, per lot, the number of minutes (`online_payment_grace_minutes`, 5 to 120, default 15) a customer has to leave after paying online. WHEN a session is closed at an exit instant not later than `online_paid_at` plus that window, THE SYSTEM SHALL charge exactly the amount paid online and require no desk payment. WHEN the exit instant is later, THE SYSTEM SHALL recompute the fare for the whole stay and require at the desk only the difference between the new charge and the amount paid online.

THE SYSTEM SHALL set `online_paid_at` to the time the customer paid according to the gateway, not to the time the payment was credited. IF that time is missing, unreadable, in the future or before the intent was created, THEN THE SYSTEM SHALL use the current time. The reports SHALL keep using the time of crediting.

#### Scenario: Leaves inside the window
- **WHEN** the customer paid 6000 online ten minutes ago and the fare is now 7000
- **THEN** check-out charges 6000 and the desk collects nothing

#### Scenario: Leaves after the window
- **WHEN** the customer paid 6000 online forty minutes ago and the fare is now 9000
- **THEN** check-out stores `amount_charged = 9000`, `online_paid_amount = 6000` and the desk collects 3000

#### Scenario: Payment credited late
- **WHEN** a payment made three hours ago is credited now and the stay kept running
- **THEN** it is credited in full, no grace window opens and the desk collects only the difference

#### Scenario: Window out of range
- **WHEN** an admin sets the grace to 3 minutes
- **THEN** the update is rejected by the check constraint

### Requirement: Public page shows the payment panel
WHEN the public session page loads an open session of a lot with online payments enabled and an amount due, THE SYSTEM SHALL show the amount due, the pay action and the grace minutes. WHEN the return URL carries a payment reference, THE SYSTEM SHALL poll the intent status every three seconds for at most 180 seconds and show approved, declined or still-pending. The page SHALL handle loading, nothing due, error with retry and success states.

#### Scenario: Pay panel
- **WHEN** a customer opens the QR page of an open session with 6000 due
- **THEN** the panel shows "6.000", a "Pagar en línea" action and the grace hint

#### Scenario: Approved after return
- **WHEN** the customer returns with a reference and the webhook already approved it
- **THEN** the page shows "Pago recibido" and the time before which to leave

#### Scenario: Service unavailable
- **WHEN** the intent request fails with `PaymentsNotConfiguredError`
- **THEN** the page shows a localized message telling the customer to pay at the desk, with a retry action

### Requirement: Online payments are limited to the lot's admins and the service role
The system SHALL let only lot admins read `payment_intents` of the active lot and SHALL give no authenticated role access to `payment_events`. The system SHALL list approved online payments of a window through `report_online_payments`, restricted to lot admins and to the active lot.

#### Scenario: Operator reads nothing
- **WHEN** an operator selects from `payment_intents`
- **THEN** no rows are returned

#### Scenario: Other lot is isolated
- **WHEN** an admin of lot 1 calls `report_online_payments`
- **THEN** intents of lot 2 are not listed

#### Scenario: Operator report
- **WHEN** an operator calls `report_online_payments`
- **THEN** the system raises `AdminRequiredError`

### Requirement: Online payments are Colombia-only
THE SYSTEM SHALL allow `online_payments_enabled` only for a lot whose country is `CO` and currency is `COP`. IF an admin enables online payments elsewhere, THEN THE SYSTEM SHALL reject the change with `OnlinePaymentsUnavailableError`. IF an admin changes the country or the currency of a lot away from CO/COP while online payments are enabled, THEN THE SYSTEM SHALL reject it with the same error. The settings page SHALL disable the online-payment controls, switch them off when another country or currency is chosen and explain that the gateway only works in Colombia with COP.

#### Scenario: Brazilian lot cannot enable
- **WHEN** an admin of a BR/BRL lot sets `online_payments_enabled = true`
- **THEN** the update fails with `OnlinePaymentsUnavailableError`

#### Scenario: Colombian lot with USD cannot enable
- **WHEN** an admin of a CO/USD lot sets `online_payments_enabled = true`
- **THEN** the update fails with `OnlinePaymentsUnavailableError`

#### Scenario: Leaving Colombia while enabled
- **WHEN** an admin of a CO/COP lot with online payments enabled sets `country = 'US'`
- **THEN** the update fails with `OnlinePaymentsUnavailableError` and the country stays CO

