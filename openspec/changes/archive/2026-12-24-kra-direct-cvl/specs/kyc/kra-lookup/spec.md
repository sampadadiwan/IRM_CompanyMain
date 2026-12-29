# Spec Delta

## ADDED Requirements

### Requirement: Direct KRA lookup at CVL
For a fund whose lookups go to CVL, a KRA lookup SHALL find which KRA holds the PAN and fetch the record from it
with the KYC's PAN and date of birth (date of incorporation for a non-individual), data only. Calls SHALL leave
through the configured egress proxy over TLS 1.2 or higher with the server certificate verified. The KRA service provider
setting SHALL NOT be required.

#### Scenario: Record held by CVL
- **WHEN** a lookup runs for PAN ABCDE1234F, date of birth 16 August 1985, and CVL reports status 007
- **THEN** the record is fetched from CVLKRA with date of birth "16/08/1985" and offered for review

#### Scenario: Record held by another KRA
- **WHEN** CVL reports status 107 for the PAN
- **THEN** the record is fetched from NDML and offered for review as "Validated (held by NDML)"

#### Scenario: No record at any KRA
- **WHEN** CVL reports the PAN as not available
- **THEN** no fetch is made and the user sees "No KRA record was found" for the PAN

#### Scenario: Company KYC
- **WHEN** a lookup runs for a non-individual KYC incorporated on 14 June 2011
- **THEN** the fetch carries "14/06/2011"

#### Scenario: No service provider set
- **WHEN** a lookup runs for a connected fund that has no KRA service provider
- **THEN** the lookup runs

#### Scenario: Login reused and renewed
- **WHEN** two lookups run for the same fund on the same day
- **THEN** CVL is asked for a token once
- **WHEN** CVL answers a call with "invalid token"
- **THEN** a new token is fetched and the call is made once more

### Requirement: Direct answers are stored and shown like Digio answers
A CVL record SHALL fill the same name, email, phone, permanent address and correspondence address as a Digio answer,
and the existing review, match badges and reuse windows SHALL apply unchanged. The rest of what CVL returned about
the investor SHALL be kept with the stored answer.

#### Scenario: Fields mapped
- **WHEN** CVL returns a Validated record with a name, mobile, email and both addresses
- **THEN** the KRA review shows those values for name and both addresses, and applying them fills the KYC

#### Scenario: Unknown state code
- **WHEN** CVL returns a state code that is not in the known list
- **THEN** the address is still shown, with the code as CVL sent it

#### Scenario: Reuse unchanged
- **WHEN** a Validated CVL answer is 5 minutes old and the user re-opens the KRA step with the same PAN and date of birth
- **THEN** the stored answer is shown and CVL is not called

#### Scenario: Answer for another PAN
- **WHEN** CVL returns a record whose PAN differs from the one asked for
- **THEN** nothing from it is stored or shown and the lookup fails as "registry not responding"

### Requirement: Direct KRA failures are explained by cause
A failed direct lookup SHALL show the same message as the equivalent Digio failure where the cause is the investor's
details or the registry. A failure caused by the fund's CVL account SHALL say so without asking the user to check
the PAN or date of birth, SHALL NOT be reused, and SHALL alert CapHive support at most once per fund per day.

#### Scenario: Date of birth does not match
- **WHEN** CVL answers the fetch with WEBERR-012
- **THEN** the user sees that the date of birth doesn't match and to check it with the investor

#### Scenario: Invalid PAN
- **WHEN** CVL answers with WEBERR-027 or status 999
- **THEN** the user sees that KRA says the PAN isn't valid

#### Scenario: Record not Validated
- **WHEN** CVL returns a record with status 103
- **THEN** the user sees "KRA has a record for PAN ABCDE1234F, but its status is On Hold (held by NDML), code 103" and no values can be copied

#### Scenario: Fund's CVL account refused
- **WHEN** CVL answers WEBERR-001, WEBERR-013, WEBERR-023, WEBERR-026 or WEBERR-029
- **THEN** the user sees "KRA isn't working for this fund right now because of its KRA account. CapHive support has been told.", the answer is recorded as "Not Configured", and support is emailed with the fund and the error code

#### Scenario: Second refusal the same day
- **WHEN** a second lookup for the fund is refused for its account on the same day
- **THEN** no second email is sent

#### Scenario: CVL not responding
- **WHEN** a CVL call times out, the proxy is down or the answer cannot be decrypted
- **THEN** the user sees "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it."
