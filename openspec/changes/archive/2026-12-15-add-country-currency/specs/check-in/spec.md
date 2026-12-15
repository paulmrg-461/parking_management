## ADDED Requirements

### Requirement: Country-aware plate hint
THE plate field SHALL normalize what the operator types (upper case, no whitespace; for BR and US also no hyphens or dots) and SHALL show a non-blocking hint WHEN the plate does not match the lot country's usual formats: CO `ABC123` (cars) and `ABC12D`/`ABC12` (motorcycles); BR Mercosur `ABC1D23` and old `ABC1234`; US 2 to 8 letters or digits. The hint SHALL NOT prevent check-in, and the server's plate acceptance SHALL NOT change.

#### Scenario: Mercosur plate in Brazil
- **WHEN** an operator of a BR lot types `abc-1d23`
- **THEN** the field holds `ABC1D23` and shows no hint

#### Scenario: Unusual plate in Colombia
- **WHEN** an operator of a CO lot types `R12345`
- **THEN** a hint says the plate is unusual for Colombia and check-in is still allowed
