# kyc/kra-lookup Specification

## Purpose
Looks up an investor's existing KYC record in KRA (through Digio) from a KYC's PAN and date of birth, so a
fund user or the investor can pre-fill the KYC's name and addresses from a Validated record without
repeating paid lookups or creating duplicate KYCs.

## Requirements

### Requirement: KRA request carries day-first date of birth
A KRA lookup SHALL send the KYC's PAN and its date of birth formatted day-first (DD/MM/YYYY). For a
non-individual KYC the date of incorporation SHALL be sent in the same field and format. The lookup SHALL ask
for data only (no images or documents). The lookup SHALL call Digio's download_pan endpoint. Where Digio's live
account keys are configured (staging), KRA lookups SHALL use the live account; production SHALL always use its own
account, and an environment without the live keys SHALL use its own account.

#### Scenario: Day greater than 12
- **WHEN** a KRA lookup runs for PAN ABCDE1234F with date of birth 16 August 1985
- **THEN** the request carries date of birth "16/08/1985"

#### Scenario: Day 12 or less
- **WHEN** a KRA lookup runs with date of birth 5 March 1990
- **THEN** the request carries "05/03/1990", not "03/05/1990"

#### Scenario: Live Digio only where its keys are set
- **WHEN** a KRA lookup runs in an environment with the live Digio keys configured (staging)
- **THEN** it calls live Digio, and KRA calls the download_pan endpoint
- **WHEN** it runs without those keys, or in production
- **THEN** it calls the environment's own Digio account

#### Scenario: KRA service provider required
- **WHEN** KRA is turned on for an entity with no KRA service provider
- **THEN** it is refused with "KRA service provider (NDML, CDSL or CAMS) is required to enable KRA"; only NDML, CDSL or CAMS are accepted
- **WHEN** an entity that already had KRA on has no provider and a KRA lookup runs
- **THEN** no call is made and the user is told the provider isn't set
- **WHEN** a KRA lookup runs for an entity with provider CDSL
- **THEN** the request carries service_provider "CDSL"

#### Scenario: FI code required for CKYC only
- **WHEN** an entity with no FI code turns on KRA
- **THEN** it saves, because KRA never sends the FI code
- **WHEN** it turns on CKYC without an FI code
- **THEN** it is refused with "FI code is required to enable CKYC"

#### Scenario: Company KYC
- **WHEN** a KRA lookup runs for a non-individual KYC incorporated on 14 June 2011
- **THEN** the request carries "14/06/2011" as the date

### Requirement: KRA addresses are complete and readable
Addresses read from a KRA answer SHALL include address lines 1 to 3, city, state, country and pincode, with
state and country as names rather than KRA codes. The same reading SHALL apply to KRA answers stored before
this change.

#### Scenario: Pincode and names
- **WHEN** KRA returns a permanent address "12 Lake View", "Andheri", city "Mumbai", state Maharashtra, country India, pincode "400053"
- **THEN** the permanent address shows "12 Lake View, Andheri, Mumbai, Maharashtra, India - 400053"

#### Scenario: Address matches the KYC
- **WHEN** the KYC's permanent address is "12 Lake View Andheri Mumbai Maharashtra India 400053" and KRA returns the address above
- **THEN** the permanent address shows "Match"

#### Scenario: Stored answer from before the change
- **WHEN** a KRA answer saved before this change holds its pincode under the KRA pincode field
- **THEN** the shown address includes that pincode

### Requirement: Only Validated KRA records are usable
A KRA answer SHALL be usable for pre-filling only when its KYC status code is 007 (Validated). Any other status
SHALL be shown with its status name and code, and SHALL NOT offer field selection or copying.

#### Scenario: Validated
- **WHEN** KRA returns status "Validated", code "007"
- **THEN** the user is offered the KRA values to copy into the KYC

#### Scenario: On Hold
- **WHEN** KRA returns status "On Hold", code "003"
- **THEN** the user sees "KRA has a record for PAN ABCDE1234F, but its status is On Hold, code 003" and no values can be copied

### Requirement: KRA failures are explained by cause
A failed KRA lookup SHALL show a plain message naming the cause and the next action, with KRA's own text
kept in brackets. Causes SHALL be distinguished at least as: registry not responding; PAN not found with this
date of birth; date of birth does not match; PAN rejected as invalid; record not shareable by this KRA; and a
record in a non-Validated status.

#### Scenario: Date of birth error code
- **WHEN** KRA answers with error "ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE"
- **THEN** the user sees that the date of birth doesn't match and to check it with the investor, followed by "(KRA said: ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE)"

#### Scenario: Request rejected
- **WHEN** KRA answers HTTP 400 with code "REQUEST_VALIDATION_FAILED"
- **THEN** the user does not see "No KRA record was found", and sees that KRA rejected the details with KRA's text in brackets

#### Scenario: Digio account not set up
- **WHEN** Digio answers HTTP 403 with code "CREDENTIALS_NOT_CONFIGURED" (or "API_DEPRECATED")
- **THEN** the user sees that KRA isn't set up on our Digio account, not to check the PAN or date of birth; the answer is recorded as "Not Configured" and is not reused, so the next lookup calls KRA again

#### Scenario: Registry down
- **WHEN** the KRA call times out
- **THEN** the user sees "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it."

### Requirement: Date of birth required for a KRA lookup
When KRA is enabled for the KYC's entity and a PAN is entered, the lookup form SHALL require a date of birth
(date of incorporation for non-individuals) and SHALL refuse to save or look up without it. Choosing to
continue without the lookup SHALL NOT require it.

#### Scenario: Blank date of birth
- **WHEN** a fund user enters PAN ABCDE1234F, leaves date of birth blank and clicks Next
- **THEN** nothing is saved, KRA is not called, and "Date of birth is required for KRA" shows under the field

#### Scenario: Skipping the lookup
- **WHEN** the user leaves date of birth blank and clicks "Continue without KRA"
- **THEN** the KYC is saved and the full KYC form opens

### Requirement: Stored answers are reused and retries need a change
A KRA lookup, re-fetch or retry for a KYC whose PAN and date of birth equal those of its stored KRA answer
SHALL show the stored answer without calling KRA when its outcome was not "registry not responding" and it is
under 10 minutes old for a Validated answer, or under 6 hours old for any other answer. Where the user asked to try again, the reason SHALL be shown ("Change the PAN or
date of birth to try again", or for a Validated answer "KRA was checked less than 10 minutes ago"). A lookup
after the PAN or date of birth changed, after "registry not responding", or once the stored answer is past its
window SHALL call KRA.

#### Scenario: Refresh after a failure
- **WHEN** a lookup returned "not found" 2 minutes ago and the user refreshes the KRA lookup page
- **THEN** the same message is shown and KRA is not called

#### Scenario: Unchanged retry refused
- **WHEN** the last answer was "date of birth doesn't match" 10 minutes ago and the user has not changed PAN or date of birth
- **THEN** Try again is disabled with "Change the PAN or date of birth to try again" and KRA is not called

#### Scenario: Retry after registry down
- **WHEN** the last outcome was "registry not responding" and the user clicks Try again with unchanged details
- **THEN** KRA is called again

#### Scenario: Failure past its window
- **WHEN** the stored "not found" answer is 7 hours old and the user clicks Try again with unchanged details
- **THEN** KRA is called again

### Requirement: Support can force a KRA re-fetch
When a support user opens the KRA step or the KRA data page with `debug=true`, a "Force re-fetch" action SHALL
be shown that calls KRA regardless of the stored answer's age. The action SHALL NOT be shown to anyone else,
and a force request from a user who is not support SHALL follow the normal reuse rule. Every forced call SHALL
be recorded in the KRA answer's call history.

#### Scenario: Support forces within the window
- **WHEN** a support user opens the KRA data page with debug=true for an answer fetched 2 minutes ago and clicks Force re-fetch
- **THEN** KRA is called again and the call history records a forced re-fetch

#### Scenario: Non-support force ignored
- **WHEN** a fund user without the support role sends a re-fetch request with force for an answer fetched 2 minutes ago
- **THEN** KRA is not called and "KRA was checked less than 10 minutes ago" is shown

#### Scenario: Hidden without debug
- **WHEN** a support user opens the KRA data page without debug=true
- **THEN** no Force re-fetch action is shown

### Requirement: Fix and retry on the failure screen
A failed or impossible KRA lookup SHALL show the KYC's PAN and date of birth as editable fields on the same
screen. Submitting changed values SHALL save them on the KYC (same validation as the lookup form) and then look
KRA up with them.

#### Scenario: Corrected date of birth
- **WHEN** KRA said the date of birth doesn't match for 16/08/1958 and the user changes it to 16/08/1985 and clicks Try again
- **THEN** the KYC's date of birth becomes 16 August 1985 and KRA is called with "16/08/1985"

#### Scenario: Older KYC without a date of birth
- **WHEN** the KRA step opens for a KYC with no date of birth
- **THEN** the date of birth field is shown empty and editable, and no KRA call is made until it is filled

### Requirement: Field review on the KRA step when CKYC is off
When KRA is enabled and CKYC is not, a Validated KRA answer SHALL be presented on the KRA step as a per-field
choice between the KYC's current value and KRA's for name, permanent address and correspondence address. A
field with a current value SHALL default to it; an empty field SHALL default to KRA's value. Applying the
choice SHALL change only the fields where KRA was picked and SHALL save KRA's email and phone to their KRA
custom fields. The full KRA details SHALL be available collapsed below. No text, button, step or column on the
lookup screens SHALL mention CKYC.

#### Scenario: Keep name, take addresses
- **WHEN** the KYC's name is "Rahul Mehta", its addresses are empty, KRA returns "Rahul K Mehta" and both addresses, and the user clicks Use selected without changing the defaults
- **THEN** the name stays "Rahul Mehta" and both addresses are filled from KRA

#### Scenario: No CKYC wording
- **WHEN** a fund manager with KRA on and CKYC off runs a KRA lookup
- **THEN** the steps read Details, KRA, Review, Complete KYC, the skip button reads "Continue without KRA", and no "CKYC" text appears on the lookup, KRA or review screens

#### Scenario: CKYC on is unchanged
- **WHEN** a fund manager with both KRA and CKYC on runs a Validated KRA lookup
- **THEN** the KRA step offers Continue to CKYC as today and the comparison happens on the review screen

### Requirement: Who may apply KRA data to a filled-in KYC
A fund user who may edit the KYC SHALL be able to apply KRA values through the field review even when the
KYC's name and addresses are already filled. An investor whose KYC already has name and addresses SHALL see the
review read-only with an explanation and SHALL NOT be able to apply KRA values, including by a direct request.
A verified KYC SHALL stay read-only for everyone, as today.

#### Scenario: Fund user on a filled-in KYC
- **WHEN** a fund user opens the KRA review for a KYC whose name and addresses are filled and picks KRA's correspondence address
- **THEN** only the correspondence address changes

#### Scenario: Investor on a filled-in KYC
- **WHEN** an investor whose name and addresses are filled opens the KRA review
- **THEN** the choices and Use selected are disabled with "Your name and addresses are already filled in…"

### Requirement: No duplicate KYC from Back and Next
Resubmitting the lookup form of a new KYC from the same browser session after it already created a KYC SHALL
update that KYC instead of creating another, subject to the normal access check. Because browsers usually reload
the form on Back, a new lookup form opened for an investor whose KYC this session started in the last 30 minutes,
and which is not yet submitted or verified, SHALL continue that KYC and say so, with a "Start a separate KYC
instead" link that creates a new one. A submission from another session, or by an API caller, SHALL behave as
before.

#### Scenario: Back then Next
- **WHEN** a fund user submits the new-KYC lookup form, presses browser Back and clicks Next again
- **THEN** the investor still has exactly one KYC, holding the values from the second submission

#### Scenario: Start a separate KYC instead
- **WHEN** the lookup form says it continues the KYC started a moment ago and the user clicks "Start a separate KYC instead" and submits
- **THEN** a second KYC is created for the investor and the first is unchanged

### Requirement: One request per click
Next, Try again, Use selected, Re-fetch and Fetch KRA data SHALL be disabled with a busy indicator from the
moment they are clicked until the page changes, so a double-click sends one request.

#### Scenario: Double-click on Next
- **WHEN** a user double-clicks Next on the lookup form
- **THEN** one KYC is saved and KRA is called once

### Requirement: Lookup navigation and actions
The KRA step SHALL offer, in this order: Back (to the lookup form for this KYC), Continue without KRA data, and
one primary action (Use selected or Try again). The KRA data page SHALL offer Back to KYC, Delete, Edit,
Re-fetch and Review & use on one row, with Re-fetch following the retry rule. The KRA data form SHALL label its
submit "Fetch KRA data", offer Cancel back to the KYC, mark the date of birth required, and show errors under
each field. The KYC page menu SHALL offer Review KRA data whenever KRA is enabled and a KRA answer exists.

#### Scenario: Back from the KRA step
- **WHEN** a user clicks Back on the KRA step of a new KYC
- **THEN** the lookup form opens for the same KYC with its PAN and date of birth filled in

#### Scenario: Review from the KYC page with CKYC off
- **WHEN** a fund user with KRA on and CKYC off opens the menu on a KYC that has a KRA answer
- **THEN** "Review KRA data" is listed and opens the field review

#### Scenario: KRA data form wording
- **WHEN** a fund user opens Fetch KRA Data from the KYC page
- **THEN** the submit button reads "Fetch KRA data" and a Cancel link returns to the KYC page
