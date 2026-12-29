# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# @ckyc-http
# Feature: CKYC 2.0 lookup through the fund's hosted service
#
#   Looking up a KYC's PAN in the CKYC registry through Acme's CapHive-hosted Digio service. The
#   registry answer, consent and OTP limits belong to the person (Acme + PAN), so every KYC of Sourav
#   at Acme shares them. The service is faked over HTTP by CkycFake.
#   openspec/changes/archive/2026-12-24-ckyc-2-0-digio/business-rules.md › 2. Lookup, and X5 from › 1. Connection
#
#   Background:
#     Given Acme Capital has a Live, Connected CKYC connection and Meera is signed in
#     And "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And the CKYC registry has Sourav Kumar's record
#
#   # H4 — Happy path: one record found; the OTP goes to the record's contacts
#   Scenario: One record found
#     When Meera looks up "KYC 1"
#     Then the page shows "Found in the CKYC registry: Sourav Kumar · KYC date 21/09/2026"
#     And the OTP screen is shown
#     And the CKYC service was asked 1 time to search
#
#   # H5 — Happy path: the right OTP downloads the record; consent and the CKYC number are kept
#   Scenario: Correct OTP
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "123456"
#     Then the page shows "CKYC Data found for PAN: MICPK8406Q"
#     And the CKYC identity of "KYC 1" has consent on file and CKYC number "61695549804457"
#
#   # H6 — Happy path: Select CKYC Data fills the KYC from the record
#   Scenario: Select CKYC data
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "123456"
#     And Meera clicks "Select CKYC Data"
#     Then "KYC 1" has the name "Sourav Kumar" and the record's addresses
#     And the CKYC data of "KYC 1" shows CKYC number "61695549804457"
#
#   # H7 — Happy path: consent already on file skips the OTP
#   Scenario: Second lookup skips the OTP
#     Given Sourav Kumar's consent is on file at Acme Capital
#     When Meera looks up "KYC 1"
#     Then the page shows "Consent already on file"
#     And the CKYC service was asked 1 time to download
#     And no OTP was sent
#
#   # H8 — Happy path: consent given through one KYC serves the person's other KYCs
#   Scenario: Consent shared across KYCs
#     Given "KYC 2" is a joint KYC of Sourav Kumar with PAN "MICPK8406Q"
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "123456"
#     And Meera looks up "KYC 2"
#     Then the page shows "Consent already on file"
#     And the CKYC service was asked 1 time to initiate with an OTP
#
#   # H9 — Happy path: a legal entity's OTP is sent when the record is opened, with no consent choice
#   Scenario: Legal entity OTP
#     Given "KYC 3" is a non-individual KYC of Sourav Holdings Pvt Ltd with PAN "AAECS1234K"
#     And the CKYC registry has the record of Sourav Holdings Pvt Ltd
#     When Meera looks up "KYC 3"
#     Then the OTP screen is shown
#     And the last initiate sent customer type "LEGAL_ENTITY" and no consent type
#
#   # H10 — Happy path: two KYCs with one PAN share one identity
#   Scenario: Two KYCs share an identity
#     Given "KYC 2" is a joint KYC of Sourav Kumar with PAN "MICPK8406Q"
#     Then "KYC 1" and "KYC 2" share one CKYC identity
#     And that identity's customer ref is "CH-<entity>-<identity>"
#
#   # H11 — Happy path: different PANs, different identities
#   Scenario: Different PANs
#     Given "Priya" is an individual KYC of Priya Shah with PAN "BQTPS5521M"
#     Then "KYC 1" and "Priya" have different CKYC identities
#
#   # H12 — Happy path: the same PAN at another entity is another identity, without Acme's consent
#   Scenario: Same PAN at another entity
#     Given Beta Ventures has a KYC with PAN "MICPK8406Q"
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "123456"
#     Then the Beta Ventures identity for PAN "MICPK8406Q" has no consent on file
#
#   # E7 — Edge case: several records; the user chooses before any OTP is sent
#   Scenario: Several records found
#     Given the CKYC registry has a second record "IOV2612020002" for PAN "MICPK8406Q" named "Sourav K Singh"
#     When Meera looks up "KYC 1"
#     Then the page shows "CKYC has 2 records for PAN MICPK8406Q"
#     And the page shows "Sourav Kumar"
#     And the page shows "Sourav K Singh"
#     And no OTP was sent
#     When Meera chooses the record "IOV2612020002"
#     Then the OTP screen is shown
#     And the CKYC service was asked 1 time to initiate with an OTP
#
#   # E8 — Edge case: no record for the PAN
#   Scenario: Not found
#     Given "Priya" is an individual KYC of Priya Shah with PAN "BQTPS5521M"
#     When Meera looks up "Priya"
#     Then the page shows "No CKYC record was found for PAN BQTPS5521M"
#     And no OTP was sent
#
#   # E9 — Edge case: CKYC 2.0 never asks for a mobile number
#   Scenario: Lookup does not ask for a mobile number
#     When Meera opens the new individual KYC form for Sourav Kumar
#     Then the form has a PAN field and no mobile number field
#
#   # E10 — Edge case: a corrected PAN moves the KYC to that PAN's identity
#   Scenario: PAN corrected on a KYC
#     Given Meera has looked up "KYC 1" with the OTP
#     When the PAN of "KYC 1" is changed to "MICPK8406R"
#     Then "KYC 1" is on the CKYC identity for PAN "MICPK8406R"
#     And the CKYC identity of "KYC 1" has no CKYC number
#
#   # E11 — Edge case: PANs are compared without spaces or case
#   Scenario: CKYC identity per fund and PAN - PAN typed loosely
#     Given "KYC 2" is a joint KYC of Sourav Kumar with PAN "micpk 8406q"
#     Then "KYC 1" and "KYC 2" share one CKYC identity
#     And that identity's PAN is "MICPK8406Q"
#
#   # E12 — Edge case: a KYC without a PAN has no identity and can't be looked up
#   Scenario: CKYC identity per fund and PAN - no PAN
#     Given "KYC 4" is a KYC of Sourav Kumar saved without a PAN
#     Then "KYC 4" has no CKYC identity
#     When Meera looks up "KYC 4"
#     Then the page shows "Add a PAN to the KYC first."
#     And the CKYC service was not called
#
#   # E13 — Edge case: deleting a KYC keeps the person's identity for their other KYCs
#   Scenario: CKYC identity per fund and PAN - KYC deleted
#     Given "KYC 2" is a joint KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And Meera has looked up "KYC 1" with the OTP
#     When "KYC 1" is deleted
#     Then the CKYC identity of "KYC 2" has consent on file and CKYC number "61695549804457"
#
#   # E14 — Edge case: a search from the last 15 days is reused
#   Scenario: Search by PAN - recent search reused
#     Given Sourav Kumar's record was found by a search 3 days ago
#     When Meera looks up "KYC 1"
#     Then the CKYC service was asked 0 times to search
#     And the OTP screen is shown
#
#   # E15 — Edge case: a wrong OTP keeps the user on the OTP screen without a new OTP
#   Scenario: Wrong OTP
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "999999"
#     Then the page shows "That OTP is not correct"
#     And the OTP screen is shown
#     And the CKYC service was asked 1 time to initiate with an OTP
#
#   # E16 — Edge case: the OTP screen shows where CKYC sent the OTP
#   Scenario: OTP sent to registered contacts
#     When Meera looks up "KYC 1"
#     Then the page shows "Mobile 84••••39"
#     And the page shows "Email so••••ar@digio.in"
#     And the OTP channel "Mobile" is chosen
#
#   # E17 — Edge case: OTP limits count across the person's KYCs
#   Scenario: Resend limit across KYCs
#     Given "KYC 2" is a joint KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And 3 OTPs were sent for PAN "MICPK8406Q" in the last 20 minutes through "KYC 1" and "KYC 2"
#     When Meera looks up "KYC 2"
#     Then the page shows "Too many OTP requests for this PAN. Please try again in 10 minutes"
#     And no OTP was sent
#
#   # E18 — Edge case: the OTP the investor received by email
#   Scenario: Correct OTP from the email
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "123456" received by "Email"
#     Then the page shows "CKYC Data found"
#     And the last download sent OTP channel "EMAIL"
#
#   # E19 — Edge case: a record fetched by CKYC 1.0 still shows
#   Scenario: Old result still shown
#     Given "KYC 1" has CKYC data fetched by CKYC 1.0 for "Dinesh Rathore" at "Bera Navoda, Jaitaran"
#     When Meera opens the CKYC data of "KYC 1"
#     Then the page shows "Dinesh Rathore"
#     And the page shows "Bera Navoda, Jaitaran"
#     And the page shows "Fetched from CKYC 1.0"
#
#   # E52 — Edge case: a lookup the fund can't make yet leaves the 1.0 record alone
#   Scenario: Old result still shown - kept while the connection isn't usable
#     Given "KYC 1" has CKYC data fetched by CKYC 1.0 for "Dinesh Rathore" at "Bera Navoda, Jaitaran"
#     And Acme's CKYC connection is "Failed"
#     When Meera looks up "KYC 1"
#     Then the page shows "CKYC is not available for this fund right now. Please contact support."
#     When Meera opens the CKYC data of "KYC 1"
#     Then the page shows "Dinesh Rathore"
#     And the page shows "Fetched from CKYC 1.0"
#
#   # E52 — Edge case: a 2.0 lookup keeps the 1.0 record in the call log
#   Scenario: Old result still shown - kept in the log when 2.0 takes over
#     Given "KYC 1" has CKYC data fetched by CKYC 1.0 for "Dinesh Rathore" at "Bera Navoda, Jaitaran"
#     When Meera looks up "KYC 1"
#     Then the OTP screen is shown
#     And the call log of "KYC 1" keeps the CKYC 1.0 record of "Dinesh Rathore"
#
#   # E53 — Edge case: a choice left open by 1.0 is searched again on 2.0
#   Scenario: Several records found - choice left by CKYC 1.0
#     Given "KYC 1" was left choosing between CKYC 1.0 records "10012345678901" and "10012345678902"
#     When Meera opens the record choice of "KYC 1"
#     And Meera chooses the record "10012345678901"
#     Then the OTP screen is shown
#
#   # E20 — Edge case: the stored call log has no PAN, OTP or photo in clear
#   Scenario: Access to lookups - call log masked
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "123456"
#     Then the call log of "KYC 1" does not contain "MICPK8406Q" or "123456" or the photo
#
#   # X5 — Error: the connection's last test failed
#   Scenario: Actions refused when the connection later fails
#     Given Acme's CKYC connection is "Failed"
#     When Meera looks up "KYC 1"
#     Then the page shows "CKYC is not available for this fund right now. Please contact support."
#     And the CKYC service was not called
#
#   # X6 — Error: the service times out
#   Scenario: Search by PAN - service times out
#     Given the CKYC service does not answer searches
#     When Meera looks up "KYC 1"
#     Then the page shows "The CKYC registry isn't responding right now"
#     And the CKYC data of "KYC 1" has status "Unavailable"
#
#   # X7 — Error: a resend within 90 seconds
#   Scenario: Resend too soon
#     When Meera looks up "KYC 1"
#     And Meera asks for another OTP
#     Then the page shows "Please wait"
#     And the page shows "seconds before requesting another OTP"
#     And the CKYC service was asked 1 time to initiate with an OTP
#
#   # X8 — Error: the registry refuses the download for another reason
#   Scenario: Download refused by the registry
#     Given the CKYC service refuses downloads with "Record is under review at CERSAI"
#     When Meera looks up "KYC 1"
#     And Meera enters the OTP "123456"
#     Then the page shows "Registry said: Record is under review at CERSAI"
#     And the OTP screen is shown
#
#   # X9 — Error: a UAT connection is never used for real lookups
#   Scenario: Actions refused on a connection that isn't usable
#     Given Acme's CKYC connection is a Connected UAT connection
#     When Meera looks up "KYC 1"
#     Then the page shows "CKYC is not available for this fund right now. Please contact support."
#     And the CKYC service was not called
#
#   # X10 — Error: the service fails with HTTP 500
#   Scenario: Search by PAN - service error
#     Given the CKYC service answers searches with HTTP 500
#     When Meera looks up "KYC 1"
#     Then the page shows "The CKYC registry isn't responding right now"
#
#   # X11 — Error: the service refuses CapHive's API login
#   Scenario: Search by PAN - login refused
#     Given the CKYC service answers searches with HTTP 401
#     When Meera looks up "KYC 1"
#     Then the page shows "CKYC is not available for this fund right now. Please contact support."
#     And Acme's CKYC connection has status "failed"
#     And CapHive operations get a "CKYC login refused for Acme Capital" email
#
#   # X42 — Error: the registry refuses the search itself; that is not "no record", and the KYC is not marked Not Found
#   Scenario: Search by PAN - registry refuses the service's login
#     Given the CKYC registry refuses the service's login
#     When Meera looks up "KYC 1"
#     Then the page shows "CKYC could not search for PAN MICPK8406Q right now"
#     And the page does not mention "No CKYC record was found"
#     And the CKYC data of "KYC 1" is not marked "Not Found"
#
#   # X12 — Error: the service answers with something that isn't JSON
#   Scenario: Search by PAN - not JSON
#     Given the CKYC service answers searches with a non-JSON body
#     When Meera looks up "KYC 1"
#     Then the page shows "The CKYC registry isn't responding right now"
#
#   # X32 — Error: a foreign tax id in the PAN field gets no CKYC identity, and the KYC still saves
#   Scenario: CKYC identity per fund and PAN - foreign tax id
#     Given "KYC 9" is an individual KYC of Sam Lee with the foreign tax id "AB1234567890123"
#     Then "KYC 9" has no CKYC identity
#
#   # X40 — Error: the KYC page says why a KYC with a foreign tax id can't use CKYC
#   Scenario: CKYC identity per fund and PAN - foreign tax id on the KYC page
#     Given "KYC 9" is an individual KYC of Sam Lee with the foreign tax id "AB1234567890123"
#     When Meera opens the KYC "KYC 9"
#     Then the CKYC panel shows "CKYC needs an Indian PAN on the KYC (like ABCDE1234F)."
#
#   # E59 — Edge case: a kept reference the registry refuses is dropped, so the next lookup searches again
#   Scenario: Search reused - refused reference
#     Given Sourav Kumar's record was found by a search 2 days ago
#     And the CKYC service refuses the next initiate with "Invalid ckyc reference id"
#     When Meera looks up "KYC 1"
#     Then the page shows "The CKYC record could not be opened"
#     And the CKYC service was asked 0 times to search
#     When Meera looks up "KYC 1"
#     Then the OTP screen is shown
#     And the CKYC service was asked 1 time to search
#
#   # E62 — Edge case: a refusal that isn't about the reference (a limit) keeps it, so nobody searches and picks again
#   Scenario: Search reused - refusal that isn't about the reference
#     Given Sourav Kumar's record was found by a search 2 days ago
#     And the CKYC service refuses the next initiate with "Too many requests, try again later"
#     When Meera looks up "KYC 1"
#     Then the page shows "The CKYC record could not be opened"
#     When Meera looks up "KYC 1"
#     Then the OTP screen is shown
#     And the CKYC service was asked 0 times to search
#
#   # E60 — Edge case: a 2.0 lookup that finds nothing keeps the 1.0 record
#   Scenario: Old result still shown - 2.0 finds nothing
#     Given "KYC 1" has CKYC data fetched by CKYC 1.0 for "Dinesh Rathore" at "Bera Navoda, Jaitaran"
#     And the CKYC registry no longer has Sourav Kumar's record
#     When Meera looks up "KYC 1"
#     Then the page shows "No CKYC record was found for PAN MICPK8406Q"
#     When Meera opens the CKYC data of "KYC 1"
#     Then the page shows "Dinesh Rathore"
#     And the page shows "Fetched from CKYC 1.0"
