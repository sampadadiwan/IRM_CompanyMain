# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# @ckyc-http @security
# Feature: CKYC 2.0 access
#
#   CKYC lookups and registrations are paid calls that carry an investor's PAN, contacts and documents.
#   Only users who may edit the KYC can start them, and never across firms.
#   openspec/changes/archive/2026-12-24-ckyc-2-0-digio/business-rules.md › 7. Screens, access and notifications
#
#   Background:
#     Given Acme Capital has a Live, Connected CKYC connection and Meera is signed in
#     And "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And the CKYC registry has Sourav Kumar's record
#
#   # X23 — Error: a user of another firm requests Acme's lookup by URL
#   Scenario: Other firm's user refused
#     Given I am signed in as a company admin of another firm "Beta Ventures"
#     When I request the CKYC lookup of "KYC 1" by its URL
#     Then I am denied access
#     And the CKYC service was not called
#
#   # X23 (pair) — Happy path: Acme's own user starts the same lookup
#   Scenario: Own firm's user can look up
#     When Meera looks up "KYC 1"
#     Then the OTP screen is shown
#
#   # X27 — Error: support signed in as the investor can't take the investor's face check
#   Scenario: Face check not offered to fund users - impersonation
#     Given the CKYC registry has Sourav Kumar's record without a mobile or email
#     And "KYC 1" has the date of birth "09/09/2003" and the e-sign email "sourav@example.com"
#     And Sourav Kumar is signed in as the investor of "KYC 1"
#     And Sourav looks up "KYC 1"
#     And CapHive support Ravi is signed in as Sourav Kumar
#     When Ravi posts the face check of "KYC 1" with a photo
#     Then the face check is refused as not authorized
#     And the CKYC service was asked 0 times to download
#
#   # X25 — Error: a fund user who can't verify KYCs posts a registration directly
#   Scenario: User without verify rights refused
#     Given CERSAI's district master is loaded for "MH"
#     And Acme's CKYC verifying officers are "Neha Rao | Compliance Manager | EMP042 | 20023456789012"
#     And "Priya" is an individual KYC of Priya Shah with PAN "BQTPS5521M"
#     And "Priya" is verified with complete CKYC details
#     And Arjun of Acme can view but not verify KYCs and is signed in
#     When Arjun posts the registration of "Priya"
#     Then I am denied access
#     And "Priya" has 0 CKYC submissions
#     And the CKYC service was asked 0 times to register
#
#   # X25 (pair) — Happy path: Meera, who can verify, registers the same KYC
#   Scenario: User with verify rights registers
#     Given CERSAI's district master is loaded for "MH"
#     And Acme's CKYC verifying officers are "Neha Rao | Compliance Manager | EMP042 | 20023456789012"
#     And "Priya" is an individual KYC of Priya Shah with PAN "BQTPS5521M"
#     And "Priya" is verified with complete CKYC details
#     When Meera posts the registration of "Priya"
#     Then "Priya" has 1 CKYC submission
#
#   # X26 — Error: a fund's admin can't open CapHive's CKYC connection screens
#   Scenario: Fund admin refused
#     When Meera opens Admin › CKYC connections
#     Then the page shows "Not authorized."
#
#   # X28 — Error: the investor can't register their own KYC
#   Scenario: Access to registration - investor refused
#     Given CERSAI's district master is loaded for "MH"
#     And Acme's CKYC verifying officers are "Neha Rao | Compliance Manager | EMP042 | 20023456789012"
#     And "KYC 1" is verified with complete CKYC details
#     And Sourav Kumar is signed in as the investor of "KYC 1"
#     When Sourav posts the registration of "KYC 1"
#     Then I am denied access
#     And "KYC 1" has 0 CKYC submissions
#     And the CKYC service was asked 0 times to register
#
#   # X24 — Error: another firm's user posts a decision on Acme's possible duplicates
#   Scenario: Other firm's user refused a decision
#     Given "KYC 1" has a registration awaiting a decision
#     And I am signed in as a company admin of another firm "Beta Ventures"
#     When I post the decision "NM" for "KYC 1"
#     Then I am denied access
#     And the CKYC service was asked 0 times to decide
#     And the CKYC submission of "KYC 1" is "awaiting_decision"
#
#   # X24 (pair) — Happy path: Acme's own user decides
#   Scenario: Own firm's user decides
#     Given "KYC 1" has a registration awaiting a decision
#     When Meera posts the decision "NM" for "KYC 1"
#     Then the CKYC service was asked 1 time to decide
#
#   # X29 — Error: a return address that isn't a CapHive page is dropped
#   Scenario Outline: Return address off the site ignored
#     Given the CKYC registry has a second record "IOV2612020002" for PAN "MICPK8406Q" named "Sourav K Singh"
#     And Meera looks up "KYC 1"
#     When Meera opens the record choice of "KYC 1" with the return address "<address>"
#     Then "Skip for now" goes to the CKYC comparison of "KYC 1"
#
#     Examples:
#       | address                           |
#       | javascript:alert(document.cookie) |
#       | //evil.example/phish              |
#       | https://evil.example/phish        |
#
#   # X47 — Error: an employee who isn't a company admin can't make themselves a verifying officer
#   Scenario: Employee can't tag themselves a CKYC officer
#     Given Acme employee Ravi Iyer, not a company admin, is signed in
#     When Ravi saves his own profile with tags "Kpi,CkycOfficer" and CKYC number "20023456789099"
#     Then Ravi's tags are "Kpi"
#     And Ravi has no CKYC officer details
#
#   # X48 — Error: a custom-fields submission can't wipe an officer's details
#   Scenario: Officer details survive a properties update
#     Given Acme's CKYC verifying officers are "Neha Rao | Compliance Manager | EMP042 | 20023456789012"
#     When Meera saves Neha Rao's user with only the custom field "nickname" set to "Neha"
#     Then Neha Rao is still a CKYC officer with CKYC number "20023456789012"
