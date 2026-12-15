## ADDED Requirements

### Requirement: Electronic invoicing is Colombia-only
THE SYSTEM SHALL allow `fiscal_settings.mode` other than `off` only for a lot whose country is `CO` and currency is `COP`; otherwise it SHALL reject the save with `FiscalUnavailableError`. IF an admin changes the country or currency of a lot with invoicing on away from CO/COP, THEN THE SYSTEM SHALL reject it with `FiscalUnavailableError`. The invoicing page SHALL show that DIAN invoicing is only available in Colombia and disable the mode selector outside Colombia.

#### Scenario: US lot cannot turn invoicing on
- **WHEN** an admin of a US/USD lot saves fiscal settings with mode `always`
- **THEN** the save fails with `FiscalUnavailableError` and the mode stays `off`

#### Scenario: Invoicing on blocks leaving Colombia
- **WHEN** an admin of a CO/COP lot with mode `on_request` sets `country = 'BR'`
- **THEN** the update fails with `FiscalUnavailableError`
