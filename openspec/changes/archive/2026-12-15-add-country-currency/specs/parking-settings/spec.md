## ADDED Requirements

### Requirement: Lot country and currency
Each lot's settings SHALL hold a `country` (ISO 3166-1 alpha-2, one of `CO`, `US`, `BR`, default `CO`) and a `currency` (one of `COP`, `USD`, `BRL`, default `COP`). WHEN an admin saves an unknown country, THE SYSTEM SHALL reject the change with `InvalidCountryError`; WHEN an admin saves an unknown currency, THE SYSTEM SHALL reject it with `InvalidCurrencyError`. WHEN an admin picks a country on the settings page AND the currency is not locked, THE SYSTEM SHALL pre-select that country's default currency (CO→COP, US→USD, BR→BRL); the admin MAY choose another supported currency. Only admins of the lot SHALL change either value, and only for their active lot.

#### Scenario: New lot defaults
- **WHEN** a lot's settings row is created without country or currency
- **THEN** it holds `country = 'CO'` and `currency = 'COP'`

#### Scenario: Unknown country rejected
- **WHEN** an admin sets `country = 'AR'`
- **THEN** the update fails with `InvalidCountryError` and the row is unchanged

#### Scenario: Picking Brazil proposes reais
- **WHEN** an admin of a lot without monetary history picks Brazil on the settings page
- **THEN** the currency picker shows BRL before saving

#### Scenario: Other lot untouched
- **WHEN** the admin of lot 1 updates `country` with `lot_id = 2` in the filter
- **THEN** no row of lot 2 changes

### Requirement: Currency is locked by monetary history
WHILE a lot has any charged or online-paid session, shift, monthly pass, tariff, pricing rule, merchant or loyalty reward, THE SYSTEM SHALL reject a change of its currency with `CurrencyLockedError`. IF the lot has none of those rows, THEN THE SYSTEM SHALL accept the change and reset the settings amounts whose unit changed (`lost_ticket_fee` to null, `online_payment_min_amount` to 1500 for COP and 0 otherwise). A country change alone SHALL NOT be blocked by monetary history. THE SYSTEM SHALL expose `lot_region_status()` to lot admins with `country`, `currency`, `currency_locked`, `lock_reasons` (kinds of rows found), `fiscal_enabled` and `online_payments_available`; operators SHALL get `AdminRequiredError`. The settings page SHALL disable the currency picker and list the reasons when locked, and SHALL disable both region pickers WHILE the status cannot be loaded (offline).

#### Scenario: Tariffs lock the currency
- **WHEN** an admin changes COP to BRL on a lot that has one tariff
- **THEN** the update fails with `CurrencyLockedError` and `lot_region_status()` lists `tariffs`

#### Scenario: Empty lot can change currency
- **WHEN** an admin changes COP to USD on a lot with no monetary rows and a `lost_ticket_fee` of 20000
- **THEN** the currency is USD, `lost_ticket_fee` is null and `online_payment_min_amount` is 0

#### Scenario: Country change with history allowed
- **WHEN** an admin changes the country of a lot with charged sessions from CO to US while online payments and invoicing are off
- **THEN** the country is US and the currency is unchanged

#### Scenario: Offline admin cannot change region
- **WHEN** the settings page opens without a connection
- **THEN** the country and currency pickers are disabled with an explanation

### Requirement: Business timezone follows the country by default
WHEN the country of a lot changes AND its `business_timezone` equals the previous country's default (`America/Bogota`, `America/New_York`, `America/Sao_Paulo`), THE SYSTEM SHALL set it to the new country's default. IF the timezone was customized, THEN THE SYSTEM SHALL keep it.

#### Scenario: Default timezone moves
- **WHEN** a CO lot with `America/Bogota` becomes BR
- **THEN** its `business_timezone` is `America/Sao_Paulo`

#### Scenario: Custom timezone kept
- **WHEN** a CO lot with `America/Los_Angeles` becomes US
- **THEN** its `business_timezone` stays `America/Los_Angeles`
