# Spec Delta: CKYC lookup

## Purpose

Finds an investor in the CKYC 2.0 registry by PAN, obtains the investor's consent the way the registry requires, downloads the record and lets the fund pre-fill the KYC from it, sharing one registry identity across every KYC of the fund that carries the same PAN.

## ADDED Requirements

### Requirement: CKYC identity per fund and PAN
The system SHALL keep one CKYC identity per fund entity and PAN, holding the CKYC number, whether consent is on file, and registration status. Every KYC of that entity whose PAN matches SHALL use that identity. A KYC whose PAN changes SHALL move to the identity for its new PAN.

#### Scenario: Two KYCs with the same PAN share an identity
- **WHEN** Acme has an individual KYC and a joint KYC whose first holder PAN is "MICPK8406Q"
- **THEN** both KYCs show the same CKYC number and consent status

#### Scenario: Different PANs have different identities
- **WHEN** Acme has KYCs with PANs "MICPK8406Q" and "AAECS1234K"
- **THEN** each KYC has its own CKYC identity

#### Scenario: Same PAN at another fund entity is a separate identity
- **WHEN** fund entities Acme and Beta each have a KYC with PAN "MICPK8406Q"
- **THEN** each entity has its own identity and consent given to Acme does not count for Beta

#### Scenario: PAN corrected on a KYC
- **WHEN** a KYC's PAN is changed from "MICPK8406Q" to "MICPK8406R"
- **THEN** the KYC uses the identity for "MICPK8406R" and no longer shows the old CKYC number

#### Scenario: Foreign tax id in the PAN field
- **WHEN** a KYC is saved with a value that is not an Indian PAN (such as a 12-character foreign tax id) in its PAN field
- **THEN** the KYC saves and no CKYC identity is created for it

#### Scenario: Foreign tax id on the KYC page
- **WHEN** a KYC with a foreign tax id in its PAN field is opened
- **THEN** the CKYC panel says "CKYC needs an Indian PAN on the KYC (like ABCDE1234F)."

### Requirement: Search by PAN
The system SHALL search the registry by the KYC's PAN, as an individual for individual KYCs and as a legal entity for non-individual KYCs. It SHALL show each found record's name and KYC date (a search returns a registry reference, not the CKYC number, which arrives with the download). When several records are found the user SHALL choose one before any consent is requested.

#### Scenario: One record found
- **WHEN** a fund user looks up PAN "MICPK8406Q" and the registry returns one record
- **THEN** the user sees "Found in the CKYC registry: Sourav Kumar · KYC date 21/09/2026" and the consent step starts

#### Scenario: Several records found
- **WHEN** the registry returns two records for the PAN
- **THEN** the user sees both and must choose one; no consent is requested until they do

#### Scenario: Not found
- **WHEN** the registry has no record for the PAN
- **THEN** the user sees "No CKYC record was found for PAN MICPK8406Q" with options to continue by hand and, once the KYC is verified, to register with CKYC

#### Scenario: Lookup does not ask for a mobile number
- **WHEN** a fund user or investor starts a CKYC lookup
- **THEN** no mobile number is asked for

#### Scenario: Refused search reference searched again
- **WHEN** the registry refuses to open a record from a search kept from the last 15 days
- **THEN** the lookup says the record could not be opened, and the next lookup searches the PAN again

#### Scenario: Refusal that isn't about the reference
- **WHEN** the registry refuses to open a kept search reference for another reason (a limit or throttling)
- **THEN** the lookup says the record could not be opened, and the reference is kept for the next lookup

#### Scenario: Registry refuses the search
- **WHEN** the registry refuses the search itself (such as the service's login), which is not an answer about the PAN
- **THEN** the user sees "CKYC could not search for PAN … right now" with the registry's reason, not "No CKYC record was found", and the KYC's CKYC data is not marked Not Found

### Requirement: Consent on file is reused
The system SHALL download the record without asking for consent when the registry reports consent is already on file for this fund, and SHALL record consent on the identity after any successful download.

#### Scenario: Second lookup skips the OTP
- **WHEN** the investor consented to Acme earlier and a fund user looks the PAN up again
- **THEN** the record downloads straight away and the user sees "Consent already on file"

#### Scenario: Consent shared across KYCs with the same PAN
- **WHEN** consent was given while looking up the individual KYC and the user then looks up the joint KYC with the same PAN
- **THEN** the joint KYC's record downloads without an OTP

### Requirement: OTP consent
When the registry has a mobile or email for the record and consent is not on file, the system SHALL have the registry send an OTP to the registered mobile and email, SHALL show both masked, SHALL let the user say which channel's OTP they are entering, and SHALL keep today's limits: at most 3 OTPs per 30 minutes per identity, at least 90 seconds apart.

#### Scenario: OTP sent to registered contacts
- **WHEN** consent is not on file and the record has a mobile and an email
- **THEN** the OTP screen shows "Mobile 84••••39" and "Email so••••ar@digio.in" and a channel choice defaulting to Mobile

#### Scenario: Correct OTP
- **WHEN** the user enters the correct email OTP with channel Email
- **THEN** the record downloads, consent is recorded on the identity and the Compare screen opens

#### Scenario: Wrong OTP
- **WHEN** the user enters a wrong OTP
- **THEN** the OTP screen stays open with "That OTP is not correct" and no new OTP is sent

#### Scenario: Resend limit
- **WHEN** three OTPs were sent for the identity in the last 30 minutes
- **THEN** Resend is refused with "Too many OTP requests for this PAN. Please try again in N minutes"

#### Scenario: Legal entity OTP
- **WHEN** a fund user looks up a non-individual KYC's PAN and consent is not on file
- **THEN** the OTP is sent to the entity's registered contacts as soon as the record is chosen, with no consent-type choice

### Requirement: Consent without OTP
When the record has neither mobile nor email, or the user chooses not to use OTP, the system SHALL offer a face check only inside the investor's own KYC session, and a signed consent form to both investors and fund users. The consent form SHALL be generated from the registry's template with the investor's name, date of birth, PAN, the CKYC number when known and the registry's KYC reference number, and SHALL be signed through CapHive's e-sign. A form the investor signed on paper, uploaded with the tag "CKYC Download Consent", SHALL be accepted too.

#### Scenario: Investor uses face check
- **WHEN** an investor on their own KYC link chooses "Take a live photo" and the photo matches the registry
- **THEN** the record downloads and consent is recorded

#### Scenario: Face check not offered to fund users
- **WHEN** a fund user reaches the consent step for a record with no mobile or email
- **THEN** only "Send consent form to investor" is offered

#### Scenario: Signed consent form
- **WHEN** the fund user sends the consent form and the investor e-signs it
- **THEN** the signed form is sent as consent, the record downloads automatically and the fund user is notified

#### Scenario: Face check fails
- **WHEN** the registry reports the live photo does not match
- **THEN** the investor sees "The photo didn't match the registry's record" with options to retry or sign a consent form

### Requirement: Pre-fill from the downloaded record
The system SHALL let the user compare the downloaded record with the KYC and copy chosen fields into it, including the PAN card image and photograph, as the existing Compare screen does, and SHALL save the CKYC number on the identity.

#### Scenario: Select CKYC data
- **WHEN** the user clicks "Select CKYC Data" on the Compare screen
- **THEN** the KYC's name, date of birth, addresses, email and mobile are filled from the record, the PAN image is saved as the KYC's PAN document, and the KYC shows "CKYC 61695549804457"

### Requirement: Old 1.0 lookups
The system SHALL no longer call the 1.0 registry API. Lookups saved before this change SHALL stay readable. A 1.0 download SHALL stay untouched while the fund's connection is not usable; when a lookup moves the row to 2.0, the 1.0 record SHALL first be copied into the call log. A record choice or OTP left over from 1.0 SHALL start again on 2.0.

#### Scenario: Old result still shown
- **WHEN** a user opens a CKYC result saved by the 1.0 lookup
- **THEN** its name, addresses and images are shown as before, with a note "Fetched from CKYC 1.0"

#### Scenario: Old result kept while the connection is not usable
- **WHEN** a fund user looks up a KYC that has a 1.0 result and the fund's connection has failed
- **THEN** the lookup is refused with "CKYC is not available for this fund right now. Please contact support." and the 1.0 result still shows

#### Scenario: Old result kept in the call log
- **WHEN** a fund user looks up a KYC that has a 1.0 result and the connection is usable
- **THEN** the 1.0 record is copied into the call log and the OTP screen opens

#### Scenario: Choice left open by 1.0
- **WHEN** the user picks a record on a choice screen that 1.0 left open
- **THEN** the PAN is searched again on 2.0 and the OTP screen opens

#### Scenario: Old result kept when 2.0 finds nothing
- **WHEN** a KYC with a CKYC 1.0 record is looked up on 2.0 and the registry finds nothing
- **THEN** the KYC's CKYC data still shows the 1.0 record, marked "Fetched from CKYC 1.0"

### Requirement: Access to lookups
Only users who can edit the KYC, or the investor on their own KYC link, SHALL start a lookup, enter an OTP, or send a consent form, and only for a KYC of their own entity.

#### Scenario: Other firm's user refused
- **WHEN** a user of another fund entity requests the lookup for Acme's KYC directly
- **THEN** the request is refused as not authorized and no registry call is made

#### Scenario: Return address off the site ignored
- **WHEN** a lookup page is opened with a return address "javascript:…", "//host/…" or "https://host/…"
- **THEN** the address is ignored; "Skip for now" and redirects go to the KYC's CKYC comparison
