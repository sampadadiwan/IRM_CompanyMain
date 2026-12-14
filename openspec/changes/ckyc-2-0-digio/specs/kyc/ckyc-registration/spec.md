# Spec Delta: CKYC registration

## Purpose

Registers a fund's verified individual investors in the CKYC 2.0 registry, and sends later changes to their records, from the KYC page, including the registry's possible-duplicate decisions, so the fund meets its CKYC duty without re-keying data on CERSAI's portal.

## ADDED Requirements

### Requirement: Registration details
The system SHALL collect, on an individual KYC, the details the registry needs and CapHive does not hold today: a structured permanent and current address (lines, city, state code, district code and pincode from the registry's lists), father's or spouse's name, gender, proof-of-address type, how each identity document was verified, the KYC mode and the verifying officer. It SHALL pre-fill them from KRA or CKYC data when present. It SHALL list every missing or invalid item in one message before anything is sent.

#### Scenario: Pre-filled from KRA
- **WHEN** a KYC has a successful KRA result with a structured permanent address
- **THEN** the registration details form shows that address's lines, city, state and pincode pre-filled

#### Scenario: District must belong to the state and pincode
- **WHEN** the user picks state "GJ" and a pincode of a Uttar Pradesh district
- **THEN** the form shows "Pincode 211003 is not in a Gujarat district"

#### Scenario: All problems listed together
- **WHEN** the user clicks "Register with CKYC" with no photograph and no verifying officer
- **THEN** one message lists "Photograph is missing" and "Verifying officer is missing" and nothing is sent

#### Scenario: Verifying officers are tagged users
- **WHEN** a company admin tags one of the fund's users "CkycOfficer" with a designation, employee code and 14-digit CKYC number
- **THEN** that user is offered as the verifying officer; once deactivated or untagged they are no longer offered, and a KYC that picked them shows "Verifying officer is missing"

#### Scenario: Officers set by company admins only
- **WHEN** an employee who is not a company admin saves their own profile with the tag "CkycOfficer", or anyone saves a user's custom fields without the officer details
- **THEN** the tag and the officer's details stay as they were

#### Scenario: Cleared detail stays cleared
- **WHEN** the user clears a pre-filled detail (such as the middle name) and saves
- **THEN** it stays empty when the form is reopened and is sent empty

#### Scenario: Aadhaar number kept as its last 4 digits
- **WHEN** the proof of address is Aadhaar and the user saves its 12-digit number
- **THEN** only the last 4 digits are kept and shown

#### Scenario: File type the registry doesn't take
- **WHEN** a picked document is not a JPG, PDF or TIFF file
- **THEN** the form lists "<document> must be a JPG, PDF or TIFF file (<file name>)" and "Register with CKYC" is not offered

#### Scenario: Details saved before the download
- **WHEN** the details were saved with blank fields and a CKYC download arrives later
- **THEN** the blank fields fill from the download; only fields the user emptied on purpose stay empty

#### Scenario: File type checked again when sending
- **WHEN** a document is swapped for one the registry doesn't take while the submission waits to be sent
- **THEN** the submission is "Rejected" with the file-type problem and nothing is sent

### Requirement: Register with CKYC
The system SHALL offer "Register with CKYC" only on a verified individual KYC whose identity has no CKYC number and no registration in progress, for an entity whose CKYC connection is usable (Live and Connected, or Connected UAT on staging with `CKYC_ALLOW_UAT=1`). Registering SHALL send the KYC's details and its photograph, PAN and proof-of-address documents, plus a declaration signed by the investor when the fund uploaded one tagged "CKYC Declaration". The hosted service SHALL attach the registry's undertaking template.

#### Scenario: Register offered
- **WHEN** a fund user opens a verified individual KYC whose identity has no CKYC number
- **THEN** "Register with CKYC" is shown

#### Scenario: Register hidden when a CKYC number exists
- **WHEN** the KYC's identity already has CKYC number "61695549804457"
- **THEN** "Register with CKYC" is not shown and "Update CKYC record" is

#### Scenario: Register hidden on a joint KYC already registered through another KYC
- **WHEN** the investor's individual KYC registered PAN "MICPK8406Q" and the user opens the joint KYC with the same PAN
- **THEN** the panel shows "Registered via KYC: Sourav Kumar" and no Register button

#### Scenario: Register refused for a non-individual KYC
- **WHEN** a fund user opens a verified non-individual KYC with no CKYC number
- **THEN** "Register with CKYC" is not shown and the panel says "Registering companies, trusts and other entities is not available yet"

#### Scenario: Submission accepted
- **WHEN** the user registers a KYC that passes every check
- **THEN** the status shows "Submitted · Awaiting registry" with the time and the user's name

#### Scenario: Documents over the size limit
- **WHEN** the documents exceed 500 KB after the service compresses them
- **THEN** the submission is refused with "Documents are too large for the registry: the photo, PAN card, address proof and any signed declaration must be under 440 KB together. Replace the largest scans with smaller ones." and nothing is sent to the registry

#### Scenario: KYC saved before CKYC 2.0
- **WHEN** a verified KYC created before this release, with complete details, is opened and registered
- **THEN** "Register with CKYC" is offered and the registration is submitted; the post-deploy backfill links such KYCs for the KYC list

#### Scenario: Validation refusal when sent
- **WHEN** the service answers the registration with an HTTP 4xx carrying only a code and a message
- **THEN** the submission is "Rejected" with that message, not shown as submitted

#### Scenario: Refused search before registering
- **WHEN** the search before a registration is refused
- **THEN** the registration goes on and the person's kept search reference is left as it was

### Requirement: Registration status
The system SHALL track each submission until it ends and SHALL show its status on the KYC, on every KYC sharing the identity, and in a CKYC column and filter on the KYC list. A successful registration SHALL save the CKYC number on the identity. The user who submitted SHALL be notified when the submission ends or needs a decision.

#### Scenario: Registered
- **WHEN** the registry registers the investor and returns CKYC number "10042416186717"
- **THEN** the status becomes "Registered", the identity shows the number, and the submitting user is notified

#### Scenario: Registered without a CKYC number yet
- **WHEN** the registry reports SUCCESS without a CKYC number
- **THEN** the status stays "Submitted · Awaiting registry", "Register with CKYC" is not offered, and it is checked again until an answer carries the number

#### Scenario: Rejected with a reason
- **WHEN** the registry rejects the submission with "Entered Permanent District code does not exist for state GJ"
- **THEN** the status becomes "Rejected" with that reason and a "Fix and resubmit" action

#### Scenario: Registry resolves a duplicate itself
- **WHEN** the registry reports the investor already exists as record "10042416186717"
- **THEN** the status ends as "Registered" with that number and the note "Matched to an existing registry record"

#### Scenario: Filter KYCs not registered
- **WHEN** a fund user filters the KYC list by "CKYC: Not registered"
- **THEN** only verified KYCs whose identity has no CKYC number and no submission in progress are listed

#### Scenario: Registry unavailable
- **WHEN** the fund's CKYC service cannot be reached while submitting
- **THEN** the submission is retried automatically and the status shows "Waiting to send" until it goes through or ends as "Failed" after the retry limit

#### Scenario: Unexpected error while sending
- **WHEN** sending fails with an error that is neither a network nor a registry error
- **THEN** it counts as a failed send: "Waiting to send", retried, and "Failed" with "Resubmit" after the limit; the user sees "Something went wrong on CapHive's side while sending…" and the error is only logged

#### Scenario: Connection no longer usable while submitted
- **WHEN** the fund's connection fails while a submission is with the registry
- **THEN** no status call is made, nothing changes on screen, and the submission is checked again later

#### Scenario: Rejected after a registry match
- **WHEN** the registry reports REJECTED on a submission it had flagged as a confirmed match
- **THEN** the status becomes "Rejected" with the registry's reason

### Requirement: One submission at a time per identity
The system SHALL allow only one registration or update in progress per identity, across all KYCs that share it.

#### Scenario: Double click
- **WHEN** the user clicks "Register with CKYC" twice quickly
- **THEN** only one submission is created

#### Scenario: Second KYC with the same PAN while one is in progress
- **WHEN** a submission is in progress from the individual KYC and the user opens the joint KYC with the same PAN
- **THEN** the joint KYC shows "Submitted from KYC: Sourav Kumar · Awaiting registry" with no Register or Update action

### Requirement: Possible duplicate decision
When the registry reports possible duplicates the system SHALL show each one with photo, name, father's or spouse's name, age, gender, masked mobile and email and match percentage, and SHALL let a fund user either confirm one as the investor or declare that none is, before the registry's deadline.

#### Scenario: Confirm a match
- **WHEN** the user clicks "This one" on match "10042416186717"
- **THEN** the decision is sent, the submission continues as an update of that record, and the status ends as "Registered" with that number

#### Scenario: None of these
- **WHEN** the user clicks "None of these — register as new"
- **THEN** the decision is sent and the submission returns to "Awaiting registry"

#### Scenario: Deadline passes
- **WHEN** no decision is made within the registry's 15-day window
- **THEN** the status becomes "Failed" with "No decision within 15 days" and a "Resubmit" action

#### Scenario: Investor cannot decide
- **WHEN** an investor opens their own KYC while a decision is pending
- **THEN** they see "Under review by Acme Capital" and no matches

#### Scenario: Possible duplicates read when the page opens
- **WHEN** the matches were not stored by the status check and the user opens the possible duplicates
- **THEN** the matches are read from the registry, stored and shown

#### Scenario: Decision refused with a validation answer
- **WHEN** the service answers a decision with an HTTP 4xx carrying only a code and a message
- **THEN** the user sees "Registry said: <message>" and the submission still waits for a decision

### Requirement: Update a registered record
The system SHALL offer "Update CKYC record" on a verified individual KYC whose identity has a CKYC number. It SHALL send the KYC's full current details; only sections that differ from the registry SHALL be submitted. When KYCs sharing the identity disagree, the most recently verified KYC SHALL be the source and the user SHALL be shown the differing fields before confirming.

#### Scenario: Nothing changed
- **WHEN** the user updates a record whose details match the registry
- **THEN** the status shows "No changes to send"

#### Scenario: Address changed
- **WHEN** the KYC's permanent address was changed and re-verified
- **THEN** the update is submitted and ends as "Updated"

#### Scenario: KYCs disagree
- **WHEN** the individual KYC and the joint KYC with the same PAN have different permanent addresses
- **THEN** the confirmation shows "These KYCs differ: Permanent address" and names the most recently verified KYC as the one that will be sent

### Requirement: Access to registration
Only fund users who can verify the KYC SHALL register, update, resubmit or decide possible duplicates, and only for KYCs of their own entity. Investors SHALL only see the status.

#### Scenario: User without verify rights refused
- **WHEN** a fund user who can view but not verify KYCs posts the register request directly
- **THEN** the request is refused as not authorized and nothing is sent

#### Scenario: Other firm's user refused a decision
- **WHEN** a user of another fund entity posts a possible-duplicate decision for Acme's KYC
- **THEN** the request is refused as not authorized and nothing is sent
