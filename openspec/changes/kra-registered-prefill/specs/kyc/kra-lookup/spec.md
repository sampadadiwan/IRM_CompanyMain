# Spec Delta

## MODIFIED Requirements

### Requirement: Only Validated KRA records are usable
A KRA answer SHALL be usable for pre-filling when its KYC status code is 007 (Validated), or when it is a record
fetched from CVL whose status is Registered (CVL state 02, whichever KRA holds it). Any other status, and a
non-Validated answer obtained through Digio, SHALL be shown with its status name and code, and SHALL NOT offer field
selection or copying.

#### Scenario: Validated
- **WHEN** KRA returns status "Validated", code "007"
- **THEN** the user is offered the KRA values to copy into the KYC, with no "not validated" marking

#### Scenario: On Hold
- **WHEN** KRA returns status "On Hold", code "003"
- **THEN** the user sees "KRA has a record for PAN ABCDE1234F, but its status is On Hold, code 003" and no values can be copied

#### Scenario: Registered at another KRA
- **WHEN** CVL returns a record held by NDML with status Registered, code 102
- **THEN** the user is offered its name and addresses to copy into the KYC

#### Scenario: Registered at CVL
- **WHEN** CVL returns a record held by CVL itself with status Registered, code 002
- **THEN** the user is offered its name and addresses to copy into the KYC

#### Scenario: Other CVL states
- **WHEN** CVL returns a record that is Under Process, On Hold, Rejected or Deactivated
- **THEN** no values can be copied

#### Scenario: Not validated through Digio
- **WHEN** a stored record that was fetched through Digio has a status code that is not 007
- **THEN** no values can be copied

## ADDED Requirements

### Requirement: A Registered KRA record is marked as not validated
Wherever a Registered record's values are shown or offered for copying, the system SHALL mark it
"Registered, not validated". The lookup SHALL tell the user that the record is not validated and that the investor
may have to complete their KYC again for this fund. The mark SHALL apply to records stored before this behavior was
introduced, without a new lookup.

#### Scenario: KRA step with CKYC off
- **WHEN** a lookup returns a Registered record held by NDML and CKYC is off
- **THEN** the KRA step shows "KRA record found, not validated", the message "KRA has a record for PAN ABCDE1234F, but it is Registered (held by NDML), not Validated.", the field review and the badge "Registered, not validated"

#### Scenario: Review screen with CKYC on
- **WHEN** a KYC has a Registered KRA record and a downloaded CKYC record, and the user opens the review screen
- **THEN** the KRA column carries the badge "Registered, not validated" and the CKYC column does not

#### Scenario: KRA data page
- **WHEN** the user opens the data page of a Registered record
- **THEN** its status reads "Registered, not validated" and its name and addresses are shown

#### Scenario: Stored before the change
- **WHEN** a Registered answer was stored as a failed lookup before this behavior existed and the user opens the review screen
- **THEN** its values are offered with the badge and KRA is not called

#### Scenario: Stored answer shown again
- **WHEN** the user re-opens the KRA step within the reuse window of a Registered answer
- **THEN** the same record and message are shown and KRA is not called

#### Scenario: Re-fetch cannot reach KRA
- **WHEN** a Registered record is stored and a later re-fetch times out
- **THEN** the user sees "The KRA registry isn't responding right now" and not "KRA record found, not validated"

### Requirement: A Registered KRA record is not treated as validated
A Registered record SHALL NOT count as a successful KRA validation. An API lookup that returns one SHALL answer as a
failed lookup, and CKYC registration details SHALL NOT be filled from it. Existing limits on who may copy KRA data
SHALL apply unchanged.

#### Scenario: API lookup
- **WHEN** an API client requests a KRA lookup and CVL returns a Registered record
- **THEN** the response is 422 with status "kra_failed" and the not-validated message

#### Scenario: CKYC registration details
- **WHEN** CKYC registration details are prepared for a KYC whose only KRA record is Registered
- **THEN** no address, email or mobile is taken from the KRA record

#### Scenario: Investor with a filled-in KYC
- **WHEN** an investor whose KYC already has a name and addresses tries to copy a Registered record into it, including by a direct request
- **THEN** nothing is copied

### Requirement: A non-Validated KRA answer is logged with its status
When KRA returns a record that is not Validated and no error text, the system SHALL log the record's status and code
and the KRA data record's id, and SHALL NOT log it as an unknown error. The line SHALL NOT contain the PAN or any
other detail of the investor.

#### Scenario: Registered answer logged
- **WHEN** CVL returns a Registered record held by NDML
- **THEN** the log names "Registered (held by NDML)" and code 102, without "Unknown error" and without the PAN
