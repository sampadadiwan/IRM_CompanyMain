# Spec Delta

## ADDED Requirements

### Requirement: A KRA lookup needs the fund's usable KRA connection
A KRA lookup SHALL run only when the fund has a usable KRA connection. Otherwise the system SHALL NOT call Digio or
CVL, SHALL NOT change the KRA record's status or stored answer, and SHALL tell the user "KRA isn't set up for this fund
yet. Fill the KYC by hand, and ask CapHive support to connect the fund's KRA account." A stored answer SHALL remain
readable and usable regardless of the fund's connection.

#### Scenario: No connection
- **WHEN** a user looks up KRA for a fund that has KRA on and no KRA connection
- **THEN** they see "KRA isn't set up for this fund yet.", no request is made to Digio or CVL, and no Try again is offered

#### Scenario: Re-fetch without a connection
- **WHEN** a user re-fetches a KRA record, or support forces a re-fetch, for a fund with no usable connection
- **THEN** they see the same message and no request is made

#### Scenario: Stored answer inside its reuse window
- **WHEN** a KRA answer was stored 5 minutes ago and the fund's connection has since become unusable, and the user re-opens the KRA step
- **THEN** the stored answer is shown

#### Scenario: Record fetched through Digio earlier
- **WHEN** a KYC has a Validated KRA record that was fetched through Digio before this change
- **THEN** its values are shown and can be copied into the KYC, with no lookup

#### Scenario: Connected afterwards
- **WHEN** a lookup was refused as not set up and the fund's connection is then tested successfully
- **THEN** the next lookup for the same KYC goes to CVL

#### Scenario: API lookup
- **WHEN** an API client requests a KRA lookup for a fund with no usable connection
- **THEN** the response is 422 with status "kra_failed" and the not-set-up message

#### Scenario: Other Digio checks
- **WHEN** a KYC's PAN card or bank account is verified
- **THEN** the verification still goes to Digio

### Requirement: KRA lookup asks CVL with a day-first date of birth
A KRA lookup SHALL fetch the record from CVL with the KYC's PAN and its date of birth formatted day-first
(DD/MM/YYYY). For a non-individual KYC the date of incorporation SHALL be sent in the same field and format. The
lookup SHALL ask for data only (no images or documents). Turning KRA on for a fund SHALL NOT require a KRA service
provider or an FI code.

#### Scenario: Day greater than 12
- **WHEN** a KRA lookup runs for PAN ABCDE1234F with date of birth 16 August 1985
- **THEN** the request carries date of birth "16/08/1985"

#### Scenario: Day 12 or less
- **WHEN** a KRA lookup runs with date of birth 5 March 1990
- **THEN** the request carries "05/03/1990", not "03/05/1990"

#### Scenario: No service provider needed
- **WHEN** KRA is turned on for an entity
- **THEN** it saves without any KRA service provider, and no such setting is offered

#### Scenario: FI code required for CKYC only
- **WHEN** an entity with no FI code turns on KRA
- **THEN** it saves, because KRA never sends the FI code
- **WHEN** it turns on CKYC without an FI code
- **THEN** it is refused with "FI code is required to enable CKYC"

#### Scenario: Company KYC
- **WHEN** a KRA lookup runs for a non-individual KYC incorporated on 14 June 2011
- **THEN** the request carries "14/06/2011" as the date

### Requirement: KRA lookup failures are explained by cause
A failed KRA lookup SHALL show a plain message naming the cause and the next action, with KRA's own text
kept in brackets. Causes SHALL be distinguished at least as: KRA not set up for the fund; registry not responding;
PAN not found with this date of birth; date of birth does not match; PAN rejected as invalid; and a record in a
non-Validated status.

#### Scenario: Date of birth error code
- **WHEN** CVL answers the fetch with "WEBERR-012"
- **THEN** the user sees that the date of birth doesn't match and to check it with the investor

#### Scenario: Registry down
- **WHEN** the KRA call times out
- **THEN** the user sees "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it."

## REMOVED Requirements

### Requirement: KRA request carries day-first date of birth
**Reason**: It describes the Digio request: live Digio keys and a required KRA service provider.
**Migration**: Replaced by "KRA lookup asks CVL with a day-first date of birth", which keeps the date format, FI code and company scenarios.

### Requirement: KRA failures are explained by cause
**Reason**: Two of its causes exist only on Digio: a rejected Digio request and a Digio account that isn't set up.
**Migration**: Replaced by "KRA lookup failures are explained by cause". A fund that can't look up is covered by "A KRA lookup needs the fund's usable KRA connection".
