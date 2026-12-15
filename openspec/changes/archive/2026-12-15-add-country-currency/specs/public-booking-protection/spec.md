## ADDED Requirements

### Requirement: Customer phones follow the lot country
WHEN a customer books, looks up, cancels, prices or joins the waitlist of a lot, THE SYSTEM SHALL validate and normalize the phone with the lot country's mobile rule and store its national form: CO 10 digits starting with 3 (optional `57`), US 10 NANP digits (optional `1`), BR 11 digits with area code and a leading 9 (optional `55`). IF the phone does not match, THEN THE SYSTEM SHALL raise `InvalidPhoneError`. The public booking page SHALL apply the same rule client-side with the country returned by `public_availability`, falling back to CO. WHEN a pass-renewal WhatsApp message is queued with a valid national mobile of the lot's country, THE SYSTEM SHALL prefix that country's dial code (`57`, `1`, `55`) and SHALL leave any other number as given.

#### Scenario: Brazilian mobile accepted
- **WHEN** a customer of a BR lot books with `+55 11 98765-4321`
- **THEN** the hold stores `11987654321`

#### Scenario: Colombian mobile rejected in the US
- **WHEN** a customer of a US lot books with `3001112233` (exchange code starting with 1 is not a NANP number)
- **THEN** the booking fails with `InvalidPhoneError`

#### Scenario: Colombian rule unchanged
- **WHEN** a customer of a CO lot books with `+57 300 111 2233`
- **THEN** the hold stores `3001112233`

#### Scenario: Pass renewal number gets the lot dial code
- **WHEN** a renewal reminder is queued for a US lot whose pass owner phone is `2125551234`
- **THEN** the recipient is `12125551234`, and a `3001112233` owner in that lot is not prefixed with `57`
