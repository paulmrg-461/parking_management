## ADDED Requirements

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
