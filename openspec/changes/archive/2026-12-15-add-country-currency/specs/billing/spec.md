## ADDED Requirements

### Requirement: Amounts are formatted in the lot currency
THE SYSTEM SHALL format every amount (screens, `MoneyText`, PDFs, thermal receipts, public pages, server notifications and WhatsApp texts) in the lot currency from its integer minor units: COP `$5.000` (no decimals, `.` grouping), USD `US$1,234.56` (2 decimals, `,` grouping, `.` decimal), BRL `R$ 1.234,56` (2 decimals, `.` grouping, `,` decimal). Negative amounts SHALL put the sign first. Public pages SHALL format with the currency returned for the lot, not the device's. Amount parsing SHALL accept the currency's decimal separator, grouping separators and a missing fraction, and SHALL return no amount for input without digits. The SQL `format_money` SHALL produce the same text as the client for the three currencies.

#### Scenario: Brazilian real
- **WHEN** 123456 minor units are formatted for a BRL lot
- **THEN** the text is `R$ 1.234,56`

#### Scenario: Negative and zero
- **WHEN** -1250 and 0 are formatted for a BRL lot
- **THEN** the texts are `-R$ 12,50` and `R$ 0,00`

#### Scenario: BRL decimal comma parsed
- **WHEN** an operator of a BRL lot types `1.234,56`, `12,5` or `1.234`
- **THEN** the amounts are 123456, 1250 and 123400 minor units

#### Scenario: COP and USD unchanged
- **WHEN** 5000 is formatted for COP and 123456789 for USD
- **THEN** the texts are `$5.000` and `US$1,234,567.89`

#### Scenario: Server text matches
- **WHEN** `format_money(123456, 'BRL')` runs
- **THEN** it returns `R$ 1.234,56`
