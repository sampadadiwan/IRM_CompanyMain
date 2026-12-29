# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# @ckyc-http
# Feature: CKYC 2.0 possible duplicates and updates
#
#   When the registry thinks a new registration may be someone it already holds, the fund decides on
#   the possible duplicates before the registry's deadline. A registered person's record is updated from
#   the most recently verified of their KYCs. The service is faked over HTTP by CkycFake; the status
#   poll and the daily deadline sweep are run by the steps.
#   openspec/changes/archive/2026-12-24-ckyc-2-0-digio/business-rules.md › 6. Possible duplicates and updates
#
#   Background:
#     Given Acme Capital has a Live, Connected CKYC connection and Meera is signed in
#     And CERSAI's district master is loaded for "MH, UP"
#     And Acme's CKYC verifying officers are "Neha Rao | Compliance Manager | EMP042 | 20023456789012"
#     And "Priya" is an individual KYC of Priya Shah with PAN "BQTPS5521M"
#     And "Priya" is verified with complete CKYC details
#
#   # H24 — Happy path: the possible duplicates are shown with what the fund needs to decide
#   Scenario: Possible duplicate decision
#     Given the registry will report 2 possible duplicates for "Priya"
#     And Meera has registered "Priya" with CKYC
#     And the CKYC status poll runs
#     When Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Possible duplicate"
#     And the CKYC panel shows "Decide by"
#     When Meera clicks "Review possible duplicates"
#     Then the possible duplicates list "10042416186717" with "PRIYA SHAH", "RAKESH SHAH", "35", "F", "98••••45", "pr••••ah@gmail.com", "92%"
#     And the possible duplicates list "10042416180001" with "PRIYA S", "RAMESH S", "52", "F", "91••••10", "", "61%"
#     And each possible duplicate shows a photo
#     And the page shows "Decide by"
#
#   # H25 — Happy path: the fund confirms one record; the registry ends with that number
#   Scenario: Confirm a match
#     Given the registry will report 2 possible duplicates for "Priya"
#     And Meera has registered "Priya" with CKYC
#     And the CKYC status poll runs
#     When Meera opens the possible duplicates of "Priya"
#     And Meera chooses "This one" on "10042416186717"
#     Then the CKYC service was sent the decision "CM" for "10042416186717"
#     And the CKYC panel shows "Submitted · Awaiting registry"
#     When the registry answers "Priya" with status "SUCCESS" and CKYC number "10042416186717"
#     And the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Registered"
#     And the CKYC panel shows "CKYC 10042416186717"
#     And the saved possible duplicates of "Priya" keep no photos
#
#   # H26 — Happy path: a registered person's changed address is sent as an update
#   Scenario: Address changed
#     Given "Priya" is verified and its person has CKYC number "10042416186717"
#     And the permanent address of "Priya" is changed to "5 Civil Lines", pincode "211003" and re-verified
#     When Meera opens the KYC "Priya"
#     And Meera clicks "Update CKYC record"
#     Then the last registration was an update of CKYC number "10042416186717"
#     And the last registration sent the permanent address "5 Civil Lines", pincode "211003", state "UP", district "996"
#     When the registry answers "Priya" with status "SUCCESS" and CKYC number "10042416186717"
#     And the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Updated"
#     And the CKYC panel shows "CKYC 10042416186717"
#
#   # E41 — Edge case: none of the possible duplicates is the investor
#   Scenario: None of these
#     Given the registry will report 2 possible duplicates for "Priya"
#     And Meera has registered "Priya" with CKYC
#     And the CKYC status poll runs
#     When Meera opens the possible duplicates of "Priya"
#     And Meera clicks "None of these — register as new"
#     Then the CKYC service was sent the decision "NM"
#     And the CKYC panel shows "Submitted · Awaiting registry"
#
#   # E42 — Edge case: no decision by the registry's deadline
#   Scenario: Deadline passes
#     Given the registry will report 2 possible duplicates for "Priya"
#     And Meera has registered "Priya" with CKYC
#     And the CKYC status poll runs
#     And the decision deadline for "Priya" passed yesterday
#     When the daily CKYC decision sweep runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "Failed"
#     And the CKYC panel shows "No decision within 15 days"
#     And the CKYC panel offers "Resubmit"
#
#   # E43 — Edge case: an update the registry finds nothing to change in
#   Scenario: Nothing changed
#     Given "Priya" is verified and its person has CKYC number "10042416186717"
#     When Meera opens the KYC "Priya"
#     And Meera clicks "Update CKYC record"
#     And the registry answers "Priya" with status "SUCCESS", CKYC number "10042416186717" and remarks "No changes found to modify"
#     And the CKYC status poll runs
#     And Meera opens the KYC "Priya"
#     Then the CKYC panel shows "No changes to send"
#
#   # E44 — Edge case: the person's KYCs disagree; the most recently verified one is sent
#   Scenario: KYCs disagree
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 2" is a joint KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified with complete CKYC details
#     And "KYC 2" is verified with complete CKYC details
#     And "KYC 1" is verified and its person has CKYC number "61695549804457"
#     And the permanent address of "KYC 2" is changed to "5 Civil Lines", pincode "211003" and re-verified
#     When Meera opens the KYC "KYC 1"
#     And Meera clicks "Update CKYC record"
#     Then the page shows "These KYCs differ: Permanent address"
#     And the update confirmation names "KYC 2" as the KYC to send
#     And the CKYC service was asked 0 times to register
#     When Meera clicks the button to send the update
#     Then the last registration sent the permanent address "5 Civil Lines", pincode "211003", state "UP", district "996"
#
#   # X20 — Error: the investor sees the review, not the matches
#   Scenario: Investor cannot decide
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" is verified with complete CKYC details
#     And the registry will report 2 possible duplicates for "KYC 1"
#     And Meera has registered "KYC 1" with CKYC
#     And the CKYC status poll runs
#     And Sourav Kumar is signed in as the investor of "KYC 1"
#     When Sourav opens the KYC "KYC 1"
#     Then the CKYC panel shows "Under review by Acme Capital"
#     And the page does not show "Review possible duplicates"
#     When Sourav opens the possible duplicates of "KYC 1"
#     Then I am denied access
#
#   # X21 — Error: a decision on a submission that isn't waiting for one
#   Scenario: Possible duplicate decision - not waiting
#     Given Meera has registered "Priya" with CKYC
#     When Meera posts the decision "NM" for "Priya"
#     Then the page shows "This submission isn't waiting for a decision."
#     And the CKYC service was asked 0 times to decide
#
#   # X22 — Error: the service refuses the decision
#   Scenario: Possible duplicate decision - service refuses
#     Given the registry will report 2 possible duplicates for "Priya"
#     And Meera has registered "Priya" with CKYC
#     And the CKYC status poll runs
#     And the CKYC service refuses decisions with "Decision window closed at CKYCRR"
#     When Meera opens the possible duplicates of "Priya"
#     And Meera clicks "None of these — register as new"
#     Then the page shows "Registry said: Decision window closed at CKYCRR"
#     And the CKYC submission of "Priya" is "awaiting_decision"
#
#   # X33 — Error: the matches page reads missing matches even on the read-only replica
#   Scenario: Possible duplicates read when the page opens
#     Given the registry will report 2 possible duplicates for "Priya"
#     And the CKYC service can't give the possible duplicates the first time
#     And Meera has registered "Priya" with CKYC
#     And the CKYC status poll runs
#     When Meera opens the possible duplicates of "Priya" on a read-only database connection
#     Then the possible duplicates list "10042416186717" with "PRIYA SHAH", "RAKESH SHAH", "35", "F", "98••••45", "pr••••ah@gmail.com", "92%"
#
#   # X35 — Error: a 4xx answer to a decision without the usual error fields is a refusal
#   Scenario: Possible duplicate decision - refused with a validation answer
#     Given "Priya" has a registration awaiting a decision
#     And the CKYC service answers decisions with HTTP 400 code "REQUEST_VALIDATION_FAILED" and message "ckyc_number is invalid"
#     When Meera opens the possible duplicates of "Priya"
#     And Meera clicks "None of these — register as new"
#     Then the page shows "Registry said: ckyc_number is invalid"
#     And the CKYC submission of "Priya" is "awaiting_decision"
