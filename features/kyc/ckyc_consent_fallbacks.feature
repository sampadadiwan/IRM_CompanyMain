# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# @ckyc-http
# Feature: CKYC 2.0 consent without an OTP
#
#   When the investor's CKYC record has no mobile number or email, CKYC can't send an OTP. The fund sends
#   a consent form to e-sign (or uses a signed form it uploaded), or the investor takes a live photo on
#   their own KYC. The hosted service is faked over HTTP by CkycFake; e-signing is stubbed and its
#   completion simulated.
#   openspec/changes/archive/2026-12-24-ckyc-2-0-digio/business-rules.md › 3. Consent fallbacks
#
#   Background:
#     Given Acme Capital has a Live, Connected CKYC connection and Meera is signed in
#     And "KYC 1" is an individual KYC of Sourav Kumar with PAN "MICPK8406Q"
#     And "KYC 1" has the date of birth "09/09/2003" and the e-sign email "sourav@example.com"
#     And the CKYC registry has Sourav Kumar's record without a mobile or email
#
#   # H13 — Happy path: the investor takes a live photo on their own KYC
#   Scenario: Investor uses face check
#     Given Sourav Kumar is signed in as the investor of "KYC 1"
#     When Sourav looks up "KYC 1"
#     And Sourav sends a live photo that matches the record
#     Then the page shows "CKYC Data found for PAN: MICPK8406Q"
#     And the CKYC identity of "KYC 1" has consent on file and CKYC number "61695549804457"
#     And the last initiate asked for consent type "FACEAUTH" with the date of birth "09-09-2003"
#
#   # H14 — Happy path: the fund sends a consent form to e-sign
#   Scenario: Signed consent form - sent
#     When Meera looks up "KYC 1"
#     And Meera clicks "Send consent form to investor"
#     Then the page shows "A CKYC consent form was sent to sourav@example.com for e-signing"
#     And "KYC 1" has a "CKYC Consent Form" document for "sourav@example.com" to e-sign
#     And the consent form names "Sourav Kumar", "09-09-2003", "MICPK8406Q" and "IOV2612020001"
#     And the last initiate asked for consent type "PHYSICAL" with the date of birth "09-09-2003"
#
#   # H15 — Happy path: signing the form downloads the record and tells Meera
#   Scenario: Signed consent form - signed
#     When Meera looks up "KYC 1"
#     And Meera clicks "Send consent form to investor"
#     And Sourav e-signs the consent form
#     Then the CKYC identity of "KYC 1" has consent on file and CKYC number "61695549804457"
#     And Meera is told "CKYC record downloaded for Sourav Kumar"
#     And the last download sent the signed consent form
#
#   # E21 — Edge case: fund users are offered the consent form, never the face check
#   Scenario: Face check not offered to fund users
#     When Meera looks up "KYC 1"
#     Then the page shows "CKYC has no mobile number or email for Sourav Kumar"
#     And the page has a "Send consent form to investor" button
#     And the page has no "Take a live photo" button
#
#   # E22 — Edge case: a signed form the fund uploaded
#   Scenario: Consent without OTP - uploaded form
#     Given "KYC 1" has an uploaded document tagged "CKYC Download Consent"
#     When Meera looks up "KYC 1"
#     And Meera clicks "Use uploaded form"
#     Then the page shows "CKYC record downloaded for Sourav Kumar"
#     And the last download sent the uploaded consent form
#
#   # E23 — Edge case: the form is signed after the download journey expired
#   Scenario: Signed consent form - journey expired
#     When Meera looks up "KYC 1"
#     And Meera clicks "Send consent form to investor"
#     And the CKYC download journey expires
#     And Sourav e-signs the consent form
#     Then the CKYC identity of "KYC 1" has consent on file and CKYC number "61695549804457"
#     And the CKYC service was asked 3 times to initiate
#
#   # X13 — Error: the photo does not match
#   Scenario: Face check fails
#     Given Sourav Kumar is signed in as the investor of "KYC 1"
#     And the registry's photo of Sourav Kumar does not match
#     When Sourav looks up "KYC 1"
#     And Sourav sends a live photo that matches the record
#     Then the page shows "The photo didn't match the registry's record"
#     And the page has a "Take a live photo" button
#
#   # X14 — Error: the photo is too large, and nothing is sent
#   Scenario: Consent without OTP - photo too large
#     Given Sourav Kumar is signed in as the investor of "KYC 1"
#     When Sourav looks up "KYC 1"
#     And Sourav sends a live photo of 600 KB
#     Then the page shows "Photo is too large"
#     And the CKYC service was asked 1 time to initiate
