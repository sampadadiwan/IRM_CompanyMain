# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# @ckyc-http
# Feature: CKYC 2.0 registration and its status
#
#   Registering a verified individual KYC with the CKYC registry through Acme's hosted Digio service,
#   and following the submission until the registry answers. The status belongs to the person (Acme +
#   PAN), so every KYC with that PAN shows it. The service is faked over HTTP by CkycFake; the status
#   poll is run by the steps.
#   openspec/changes/archive/2026-12-24-ckyc-2-0-digio/business-rules.md › 5. Register and track, › 7. Screens
#
#   Background:
#     Given Acme Capital has a Live, Connected CKYC connection and Meera is signed in
#     And CERSAI's district master is loaded for "MH, UP, GJ"
#     And Acme's CKYC verifying officers are "Neha Rao | Compliance Manager | EMP042 | 20023456789012"
#     And "Priya" is an individual KYC of Priya Shah with PAN "BQTPS5521M"
#
#   # H19 — Happy path: a verified KYC with complete details can be registered
#   Scenario: Register offered
#     Given "Priya" is verified with complete CKYC details
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Not registered"
#     And the CKYC panel offers "Register with CKYC"
#
#   # H20 — Happy path: the submission is sent and the panel says so
#   Scenario: Submission accepted
#     Given "Priya" is verified with complete CKYC details
#     When Meera registers "Priya" with CKYC
#     Then the page shows "Submitted to CKYC"
#     And the CKYC panel shows "Submitted · Awaiting registry"
#     And the CKYC panel shows "by Meera"
#     And the CKYC service was asked 1 time to register
#
#   # H21 — Happy path: the registry registers the investor
#   Scenario: Registered
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "SUCCESS" and CKYC number "10042416186717"
#     When the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Registered"
#     And the CKYC panel shows "CKYC 10042416186717"
#     And Meera is notified "CKYC registration complete for Priya Shah: 10042416186717"
#
#   # H22 — Happy path: a joint KYC with the same PAN shows the registration made through the other KYC
#   Scenario: Register hidden on a joint KYC already registered through another KYC
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 2" is a joint KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified with complete CKYC details
#     And "KYC 2" is verified with complete CKYC details
#     And Meera has registered "KYC 1" with CKYC
#     And the registry answers "KYC 1" with status "SUCCESS" and CKYC number "10042416186717"
#     When the CKYC status poll runs
#     And Meera opens the KYC "KYC 2"
#     Then the CKYC panel shows "Registered via KYC: Sourav Kumar"
#     And the CKYC panel does not offer "Register with CKYC"
#
#   # H23 — Happy path: the list filter finds verified KYCs not yet in the registry
#   Scenario: Filter KYCs not registered
#     Given "Priya" is verified with complete CKYC details
#     And "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified and its person has CKYC number "61695549804457"
#     And "KYC 5" is an individual KYC of Anil Mehta with PAN "AKLPM7781Q"
#     When Meera filters the KYC list by "CKYC: Not registered"
#     Then the KYC list shows "Priya Shah"
#     And the KYC list does not show "Sourav Kumar"
#     And the KYC list does not show "Anil Mehta"
#
#   # H27 — Happy path: the list has a CKYC column
#   Scenario: Registration status - list column
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified and its person has CKYC number "61695549804457"
#     When Meera opens the KYC list
#     Then the KYC list has a "CKYC" column
#     And the KYC list row of "Sourav Kumar" shows "Registered"
#
#   # H28 — Happy path: a rejection is a bell notification and an email
#   Scenario: Registration status - rejection notified
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "REJECTED" and remarks "Photograph is not clear"
#     When the CKYC status poll runs
#     Then Meera is notified "CKYC registration rejected for Priya Shah"
#
#   # H29 — Happy path: the investor sees the number and nothing to do
#   Scenario: Access to registration - investor sees the status
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified and its person has CKYC number "10042416186717"
#     And Sourav Kumar is signed in as the investor of "KYC 1"
#     When Sourav opens the KYC "KYC 1"
#     Then the CKYC panel shows "CKYC 10042416186717"
#     And the CKYC panel does not offer "Register with CKYC"
#     And the CKYC panel does not offer "Update CKYC record"
#
#   # E32 — Edge case: a person with a CKYC number is updated, not registered again
#   Scenario: Register hidden when a CKYC number exists
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified with complete CKYC details
#     And "KYC 1" is verified and its person has CKYC number "61695549804457"
#     When Meera opens the KYC "KYC 1"
#     Then the CKYC panel does not offer "Register with CKYC"
#     And the CKYC panel offers "Update CKYC record"
#
#   # E33 — Edge case: companies, trusts and other entities can't be registered yet
#   Scenario: Register refused for a non-individual KYC
#     Given "KYC 3" is a non-individual KYC of Sourav Holdings Pvt Ltd with PAN "AAECS1234K"
#     And "KYC 3" is verified
#     When Meera opens the KYC "KYC 3"
#     Then the CKYC panel shows "Registering companies, trusts and other entities is not available yet"
#     And the CKYC panel does not offer "Register with CKYC"
#
#   # E34 — Edge case: two clicks make one submission
#   Scenario: Double click
#     Given "Priya" is verified with complete CKYC details
#     When Meera posts the registration of "Priya" twice
#     Then "Priya" has 1 CKYC submission
#     And the CKYC service was asked 1 time to register
#
#   # E35 — Edge case: the other KYC of the person shows the submission in progress, without actions
#   Scenario: Second KYC with the same PAN while one is in progress
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 2" is a joint KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified with complete CKYC details
#     And "KYC 2" is verified with complete CKYC details
#     And Meera has registered "KYC 1" with CKYC
#     When Meera opens the KYC "KYC 2"
#     Then the CKYC panel shows "Submitted from KYC: Sourav Kumar · Awaiting registry"
#     And the CKYC panel does not offer "Register with CKYC"
#     And the CKYC panel does not offer "Update CKYC record"
#
#   # E36 — Edge case: a late status never changes a finished submission
#   Scenario: Registration status - stale status ignored
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "SUCCESS" and CKYC number "10042416186717"
#     And the CKYC status poll runs
#     When a late status "REJECTED" arrives for the submission of "Priya"
#     Then the CKYC submission of "Priya" is "registered"
#     And the CKYC identity of "Priya" has CKYC number "10042416186717"
#
#   # E37 — Edge case: the registry matches an existing record itself
#   Scenario: Registry resolves a duplicate itself
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with a confirmed match to CKYC number "10042416186717"
#     When the CKYC status poll runs twice
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Registered"
#     And the CKYC panel shows "CKYC 10042416186717"
#     And the CKYC panel shows "Matched to an existing registry record"
#
#   # E38 — Edge case: what goes to the registry
#   Scenario: Register with CKYC - files sent
#     Given "Priya" is verified with complete CKYC details
#     And "Priya" has a signed CKYC declaration uploaded
#     When Meera registers "Priya" with CKYC
#     Then the registration sent the files "file01.jpg, file02.jpg, file03.jpg, file04.pdf"
#     And the registration listed image types "02, 03, 05, KYC_DECLARATION"
#     And the registration left the undertaking to the service
#     And the saved request of "Priya" does not contain "BQTPS5521M"
#
#   # E39 — Edge case: an unverified KYC can't be registered
#   Scenario: Register offered - not verified
#     Given "Priya" has complete CKYC details but is not verified
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel does not offer "Register with CKYC"
#     And the CKYC panel shows "Verify the KYC, then register it with CKYC."
#
#   # E40 — Edge case: a status we don't know leaves the submission as it is
#   Scenario: Registration status - unknown status
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "FOO"
#     When the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Submitted · Awaiting registry"
#     And the CKYC submission of "Priya" has Digio status "FOO"
#
#   # E45 — Edge case: the list reads every row's identity in one query
#   Scenario: Registration status - no N+1 on the list
#     Given Acme has 25 KYCs registered with CKYC
#     When Meera opens the KYC list counting CKYC identity queries
#     Then CKYC identities were read in at most 1 query
#
#   # E46 — Edge case: each status says what happens next
#   Scenario Outline: Registration status - what's next
#     Given "Priya" is verified with complete CKYC details
#     And the CKYC status of "Priya" is "<status>"
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel shows "<next>"
#
#     Examples:
#       | status          | next                                                                   |
#       | not registered  | Register with CKYC to create the investor's CKYC record.               |
#       | sending         | CapHive is sending it to the CKYC service now. Refresh in a minute.    |
#       | waiting_to_send | CapHive keeps trying to send it while the CKYC service is unreachable. |
#       | submitted       | The registry is checking it. You'll be notified when it answers.      |
#       | rejected        | Fix what the registry said, then resubmit.                             |
#       | failed          | Check the details, then resubmit.                                      |
#       | registered      | Use Update CKYC record when the investor's details change.             |
#
#   # E47 — Edge case: the list filters only through the allowed scope
#   Scenario: Filter KYCs not registered - crafted filter
#     Given "Priya" is verified with complete CKYC details
#     And "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified and its person has CKYC number "61695549804457"
#     When Meera opens the KYC list with the filter "ckyc_status_eq" "registered"
#     Then the KYC list shows "Sourav Kumar"
#     And the KYC list does not show "Priya Shah"
#     When Meera opens the KYC list with the filter "ckyc_status_eq" "anything"
#     Then the KYC list does not show "Sourav Kumar"
#     And the KYC list does not show "Priya Shah"
#
#   # E48 — Edge case: no CKYC for the fund, no panel
#   Scenario: CKYC permission gated - no panel
#     Given "Priya" is verified with complete CKYC details
#     And CKYC is not enabled for Acme Capital
#     When Meera opens the KYC "Priya"
#     Then the page has no CKYC panel
#
#   # X15 — Error: the registry rejects with a reason
#   Scenario: Rejected with a reason
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "REJECTED" and remarks "Entered Permanent District code does not exist for state GJ"
#     When the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Rejected"
#     And the CKYC panel shows "Entered Permanent District code does not exist for state GJ"
#     And the CKYC panel offers "Fix and resubmit"
#
#   # X16 — Error: documents over the registry's limit are never sent
#   Scenario: Documents over the size limit
#     Given "Priya" is verified with complete CKYC details
#     And the photograph of "Priya" is 600 KB
#     When Meera registers "Priya" with CKYC
#     Then the page shows "Documents are too large for the registry: the photo, PAN card, address proof and any signed declaration must be under 440 KB together. Replace the largest scans with smaller ones."
#     And "Priya" has 0 CKYC submissions
#     And the CKYC service was asked 0 times to register
#
#   # X17 — Error: the service can't be reached; retried, then failed
#   Scenario: Registry unavailable
#     Given "Priya" is verified with complete CKYC details
#     And the CKYC service does not answer registrations
#     When Meera registers "Priya" with CKYC
#     Then the CKYC panel shows "Waiting to send"
#     When the CKYC status poll runs 4 more times
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Failed"
#     And the CKYC panel offers "Resubmit"
#     And the CKYC service was asked 5 times to register
#
#   # X18 — Error: a rejected registration is fixed and sent again as a new submission
#   Scenario: Rejected with a reason - resubmitted
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "REJECTED" and remarks "Entered Permanent District code does not exist for state GJ"
#     And the CKYC status poll runs
#     When Meera opens the KYC "Priya"
#     And Meera clicks "Fix and resubmit"
#     Then "Priya" has 2 CKYC submissions
#     And the first CKYC submission of "Priya" is still "rejected"
#     And the CKYC panel shows "Submitted · Awaiting registry"
#
#   # X19 — Error: Digio already holds the submission from an earlier attempt
#   Scenario: Registration status - already in processing
#     Given "Priya" is verified with complete CKYC details
#     And the CKYC service answers registrations with HTTP 400 "Request is already in processing for this customer"
#     When Meera registers "Priya" with CKYC
#     Then the CKYC submission of "Priya" is "submitted"
#
#   # E54 — Edge case: SUCCESS without a CKYC number waits for the number
#   Scenario: Registered - number not in the answer yet
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "SUCCESS"
#     When the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Submitted · Awaiting registry"
#     And the CKYC panel does not offer "Register with CKYC"
#     Given the registry answers "Priya" with status "SUCCESS" and CKYC number "10042416186717"
#     When the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "CKYC 10042416186717"
#
#   # X30 — Error: an unexpected error while sending counts as a failed send
#   Scenario: Registry unavailable - unexpected error
#     Given "Priya" is verified with complete CKYC details
#     And sending registrations fails with an unexpected error
#     When Meera registers "Priya" with CKYC
#     Then the CKYC panel shows "Waiting to send"
#     When the CKYC status poll runs 4 more times
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Failed"
#     And the CKYC panel offers "Resubmit"
#
#   # X31 — Error: the connection fails while a submission is with the registry
#   Scenario: Registration status - connection no longer usable
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And Acme's CKYC connection is "Failed"
#     When the CKYC status poll runs
#     Then the CKYC service was asked 0 times for a status
#     And the CKYC submission of "Priya" is checked again later
#
#   # E55 — Edge case: a KYC saved before CKYC 2.0 can be registered, and the backfill links it for the list
#   Scenario: Register offered - KYC saved before CKYC 2.0
#     Given "Priya" is verified with complete CKYC details
#     And "Priya" was saved before CKYC 2.0
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Not registered"
#     And the CKYC panel offers "Register with CKYC"
#     When Meera registers "Priya" with CKYC
#     Then the page shows "Submitted to CKYC"
#     And "Priya" is linked to its CKYC identity
#
#   # E55 — Edge case: the post-deploy backfill links KYCs saved before CKYC 2.0
#   Scenario: Register offered - identities linked after deploy
#     Given "Priya" is verified
#     And "Priya" was saved before CKYC 2.0
#     When the CKYC identity backfill runs
#     Then "Priya" is linked to its CKYC identity
#
#   # X34 — Error: a 4xx answer without the usual error fields is still a refusal
#   Scenario: Rejected when sent - validation answer
#     Given "Priya" is verified with complete CKYC details
#     And the CKYC service answers registrations with HTTP 400 code "REQUEST_VALIDATION_FAILED" and message "personal_details.dob is invalid"
#     When Meera registers "Priya" with CKYC
#     Then the CKYC submission of "Priya" is "rejected"
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel shows "personal_details.dob is invalid"
#
#   # E56 — Edge case: a submission flagged as a confirmed match can still be rejected
#   Scenario: Rejected after the registry matched a record
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry answers "Priya" with status "REJECTED" on a confirmed match and remarks "Photograph is not clear"
#     When the CKYC status poll runs
#     Then the CKYC submission of "Priya" is "rejected"
#
#   # E56 — Edge case: the number of a matched record is not the person's number if the submission is rejected
#   Scenario: Rejected after the registry matched a record - matched number not kept
#     Given "Priya" is verified with complete CKYC details
#     And Meera has registered "Priya" with CKYC
#     And the registry matches "Priya" to CKYC number "10042416186717", then rejects it with remarks "Photograph is not clear"
#     When the CKYC status poll runs twice
#     Then the CKYC submission of "Priya" is "rejected"
#     And the CKYC identity of "Priya" has no CKYC number
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Rejected"
#     And the CKYC panel offers "Fix and resubmit"
#
#   # E57 — Edge case: a pre-filled detail the user cleared stays cleared, and isn't sent
#   Scenario: Details pre-filled - cleared value stays cleared
#     Given "Priya" has the full name "Priya Kumari Shah"
#     When Meera clears the middle name in the CKYC details of "Priya"
#     And Meera opens the CKYC details of "Priya"
#     Then the CKYC details show "first_name" "Priya", "middle_name" "", "last_name" "Shah"
#     And the CKYC details of "Priya" would send the middle name ""
#
#   # E58 — Edge case: only the last 4 digits of an Aadhaar number are kept
#   Scenario: Details - Aadhaar number kept as its last 4 digits
#     When Meera saves the CKYC details of "Priya" with Aadhaar number "1234 5678 9012" as proof of address
#     Then the saved CKYC details of "Priya" hold the proof of address number "9012"
#     When Meera opens the CKYC details of "Priya"
#     Then the CKYC details form does not show "1234 5678 9012"
#
#   # X36 — Error: the registry takes JPG, PDF and TIFF files only
#   Scenario: Details - photograph in a file type the registry doesn't take
#     Given "Priya" is verified with complete CKYC details
#     And the photograph picked for "Priya" is a PNG file
#     When Meera opens the CKYC details of "Priya"
#     Then the page shows "Photograph must be a JPG, PDF or TIFF file (signature.png)"
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel does not offer "Register with CKYC"
#
#   # E59 — Edge case: the search before a registration doesn't make an older reference look fresh
#   Scenario: Search reused - registration search
#     Given "Priya" is verified with complete CKYC details
#     And "Priya"'s person has the search reference "INOLD0000001" from 20 days ago
#     When Meera registers "Priya" with CKYC
#     Then the CKYC service was asked 1 time to search
#     And the CKYC identity of "Priya" has no search reference
#
#   # X37 — Error: a refused search before a registration leaves the person's search as it was
#   Scenario: Search reused - registration search refused
#     Given "Priya" is verified with complete CKYC details
#     And "Priya"'s person has the search reference "INOLD0000001" from 20 days ago
#     And the CKYC service answers searches with HTTP 400
#     When Meera registers "Priya" with CKYC
#     Then the CKYC identity of "Priya" still has the search reference "INOLD0000001"
#
#   # X38 — Error: a 4xx whose body isn't JSON is a refusal, not an outage
#   Scenario: Registry rejects - answer that isn't JSON
#     Given "Priya" is verified with complete CKYC details
#     And the CKYC service answers registrations with HTTP 400 and a page that isn't JSON
#     When Meera registers "Priya" with CKYC
#     Then the CKYC submission of "Priya" is "rejected"
#     And the CKYC submission of "Priya" has the remark "HTTP 400"
#     And the CKYC service was asked 1 time to register
#
#   # X39 — Error: a document swapped for a file type the registry doesn't take is caught when sending
#   Scenario: Details - file type checked again when sending
#     Given "Priya" is verified with complete CKYC details
#     And the CKYC service does not answer registrations
#     When Meera registers "Priya" with CKYC
#     Then the CKYC panel shows "Waiting to send"
#     Given the photograph picked for "Priya" is a PNG file
#     And the CKYC service answers registrations again
#     When the CKYC status poll runs
#     Then the CKYC submission of "Priya" is "rejected"
#     And the CKYC submission of "Priya" has the remark "Photograph must be a JPG, PDF or TIFF file"
#     And the CKYC service was asked 1 time to register
