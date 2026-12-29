# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# @ckyc-http
# Feature: CKYC 2.0 registration details
#
#   What a CKYC registration needs beyond the KYC, on the KYC's "CKYC details" page: pre-filled from KRA,
#   the CKYC download and the KYC, checked against CERSAI's district master, with every problem listed at
#   once. openspec/changes/archive/2026-12-24-ckyc-2-0-digio/business-rules.md › 4. Registration details
#
#   Background:
#     Given Acme Capital has a Live, Connected CKYC connection and Meera is signed in
#     And CERSAI's district master is loaded for "MH, UP, GJ"
#     And Acme's CKYC verifying officers are "Neha Rao | Compliance Manager | EMP042 | 20023456789012"
#     And "Priya" is an individual KYC of Priya Shah with PAN "BQTPS5521M"
#
#   # H16 — Happy path: KRA's structured address fills the form
#   Scenario: Pre-filled from KRA
#     Given "Priya" has a KRA result with permanent address "12 Marine Drive", "Churchgate", "Mumbai", pincode "400001"
#     When Meera opens the CKYC details of "Priya"
#     Then the CKYC details show "perm_line1" "12 Marine Drive", "perm_city" "Mumbai", "perm_pincode" "400001"
#     And the CKYC details show state "MH" and district "Mumbai" for the permanent address
#
#   # H17 — Happy path: a complete form is ready to register
#   Scenario: Registration details complete
#     Given "Priya" has a KRA result with permanent address "12 Marine Drive", "Churchgate", "Mumbai", pincode "400001"
#     And "Priya" has documents "Photo", "PAN card" and "Passport"
#     When Meera fills in the CKYC details of "Priya" completely
#     Then the page shows "CKYC details saved. Ready to register."
#     And the page shows "Ready to register"
#
#   # H18 — Happy path: the fund's officers are offered
#   Scenario: Verifying officer list
#     When Meera opens the CKYC details of "Priya"
#     Then the officer list offers "Neha Rao — Compliance Manager"
#
#   # E63 — Edge case: an officer who leaves the fund is no longer offered or accepted
#   Scenario: Officer deactivated drops off
#     Given "Priya" has a KRA result with permanent address "12 Marine Drive", "Churchgate", "Mumbai", pincode "400001"
#     And "Priya" has documents "Photo", "PAN card" and "Passport"
#     When Meera fills in the CKYC details of "Priya" completely
#     And Neha Rao's user is deactivated
#     And Meera opens the CKYC details of "Priya"
#     Then the officer list does not offer "Neha Rao — Compliance Manager"
#     And the page shows "Verifying officer is missing"
#
#   # E64 — Edge case: removing the tag has the same effect
#   Scenario: Officer untagged drops off
#     When Neha Rao's CkycOfficer tag is removed
#     And Meera opens the CKYC details of "Priya"
#     Then the officer list does not offer "Neha Rao — Compliance Manager"
#
#   # X46 — Error: an officer needs their own 14-digit CKYC number
#   Scenario: Officer tag refused without a valid CKYC number
#     When a company admin tags "Arjun Mehta" as a CKYC officer with CKYC number "12345"
#     Then the tag is refused with "must be the officer's 14-digit CKYC number"
#
#   # E24 — Edge case: the pincode must be in a district of the state
#   Scenario: District must belong to the state and pincode
#     When Meera saves the CKYC details of "Priya" with permanent state "GJ" and pincode "211003"
#     Then the page shows "Pincode 211003 is not in a Gujarat district"
#
#   # E25 — Edge case: every problem is listed at once
#   Scenario: All problems listed together
#     When Meera saves the CKYC details of "Priya" without a photo or officer
#     Then the page shows "Photograph is missing"
#     And the page shows "Verifying officer is missing"
#
#   # E26 — Edge case: the current address follows the permanent one
#   Scenario: Current address same as permanent
#     When Meera saves the CKYC details of "Priya" with the current address the same as the permanent "5 Civil Lines", pincode "211003"
#     Then the saved CKYC details of "Priya" have current address "5 Civil Lines", pincode "211003", state "UP", district "996"
#
#   # E27 — Edge case: the father's or spouse's name is needed
#   Scenario: Spouse without a name
#     When Meera saves the CKYC details of "Priya" with relation "Spouse" and no name
#     Then the page shows "Spouse's name is missing"
#
#   # E28 — Edge case: a pincode narrows the district list
#   Scenario: Districts narrowed by pincode
#     When Meera types the pincode "400001" in the permanent address of "Priya"
#     Then only the district "Mumbai" is offered for the permanent address
#
#   # E29 — Edge case: no KRA, so the CKYC download fills the form
#   Scenario: Pre-filled from the CKYC download
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And the CKYC registry has Sourav Kumar's record
#     And Meera has looked up "KYC 1" with the OTP
#     When Meera opens the CKYC details of "KYC 1"
#     Then the CKYC details show "first_name" "Sourav", "relation_first_name" "sanjay", "perm_pincode" "211003"
#     And the CKYC details show state "UP" and district "Prayagraj" for the permanent address
#
#   # E61 — Edge case: details saved before the lookup still fill their blank fields from the CKYC download
#   Scenario: Pre-filled from the CKYC download - after the details were saved
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And the CKYC registry has Sourav Kumar's record
#     When Meera saves the CKYC details of "KYC 1" without changing them
#     And Meera has looked up "KYC 1" with the OTP
#     And Meera opens the CKYC details of "KYC 1"
#     Then the CKYC details show "first_name" "Sourav", "relation_first_name" "sanjay", "perm_pincode" "211003"
#
#   # E30 — Edge case: non-individuals can't be registered yet
#   Scenario: Register refused for a non-individual KYC
#     Given "KYC 3" is a non-individual KYC of Sourav Holdings Pvt Ltd with PAN "AAECS1234K"
#     When Meera opens the CKYC details of "KYC 3"
#     Then the page shows "Registering companies, trusts and other entities is not available yet"
#
#   # E31 — Edge case: crafted fields are ignored
#   Scenario: Access to registration - crafted params
#     Given "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     When Meera sends CKYC details for "KYC 1" with "ckyc_status" "registered" and "ckyc_number" "99999999999999"
#     Then the CKYC identity of "KYC 1" is not registered and has no CKYC number
#     And the saved CKYC details of "KYC 1" have no "ckyc_status" or "ckyc_number"
