@kyc @slow
Feature: KRA lookup - request, answer, messages and reuse rule

  Worked examples: openspec/changes/kra-lookup-phase-1/design.md#worked-examples
  KRA is faked below KycVerify#get_kra_pan_response, so the real request body is built and recorded.

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"

  # H1 — Happy path: a day > 12 DOB is sent day-first, data only, and the Validated record is found
  @kra
  Scenario: Correct details find the KRA record
    Given KRA returns the found record
    When I fetch KRA data for the KYC
    Then the KRA request date of birth is "16/08/1985"
    And the KRA request asks for data only
    And the KRA request service provider is "CDSL"
    And the KYC record found message is shown

  # H2 — Happy path: the KRA address has line 3, state and country names and the pin_code
  @kra
  Scenario: KRA address is complete and readable
    Given KRA returns the found record
    When I fetch KRA data for the KYC
    Then the KRA permanent address is "12 Lake View, Andheri, Mumbai, Maharashtra, India - 400053"

  # H3 — Happy path: refreshing after a failure shows the stored answer without a new paid call
  @kra
  Scenario: Refresh after a failure does not ask KRA again
    Given KRA answers that the record is not found
    When I fetch KRA data for the KYC
    And I fetch KRA data for the KYC
    Then the fetch fails with "No KRA record was found for PAN ABCDE1234F"
    And the KRA registry was called 1 time

  # H7 — Happy path: support forces a re-fetch inside the 10-minute window; the call history records it
  @kra
  Scenario: Support forces a KRA re-fetch
    Given KRA returns the found record
    And the logged-in user has the support role
    When I fetch KRA data for the KYC
    And I send a forced KRA re-fetch
    Then the KRA registry was called 2 times
    And the KRA call history records a forced re-fetch

  # E1 — Edge case: with KRA on, a blank date of birth is refused before anything is saved
  @kra
  Scenario: Date of birth required for a KRA lookup
    When I navigate to the new individual KYC page
    And I submit the KYC lookup with PAN "ABCDE1234M" and date of birth ""
    Then the lookup form shows "Date of birth is required for KRA"
    And no KYC with PAN "ABCDE1234M" was saved
    And the KRA registry was not called

  # E2 — Edge case: a day <= 12 DOB is sent as 05/03/1990, not 03/05/1990
  @kra
  Scenario: Day 12 or less is sent day-first
    Given the investor has an unverified KYC with PAN "ABCDE1234G" born on "05/03/1990"
    And KRA returns the found record
    When I fetch KRA data for the KYC
    Then the KRA request date of birth is "05/03/1990"

  # E3 — Edge case: a company's date of incorporation goes in the same field, day-first
  @kra
  Scenario: Company KYC sends its date of incorporation
    Given the KYC is a company incorporated on "14/06/2011"
    And KRA returns the found record
    When I fetch KRA data for the KYC
    Then the KRA request date of birth is "14/06/2011"

  # E5 — Edge case: an unchanged retry within 6 hours of a failure is refused and makes no call
  @kra
  Scenario: Unchanged retry refused after a failure
    Given KRA answers that the record is not found
    When I fetch KRA data for the KYC
    And the KRA answer is 10 minutes old
    And I fetch KRA data for the KYC
    Then the KRA registry was called 1 time
    And the KRA retry is refused with "Change the PAN or date of birth to try again"

  # E6 — Edge case: after "registry not responding", the same details may be retried at once
  @kra
  Scenario: Retry after KRA was down
    Given KRA times out
    When I fetch KRA data for the KYC
    And I fetch KRA data for the KYC
    Then the KRA registry was called 2 times

  # E7 — Edge case: a failure older than 6 hours may be retried with the same details
  @kra
  Scenario: Failure past its window is asked again
    Given KRA answers that the record is not found
    When I fetch KRA data for the KYC
    And the KRA answer is 7 hours old
    And I fetch KRA data for the KYC
    Then the KRA registry was called 2 times

  # E10 — Edge case: an answer stored before this change still shows its pincode
  @kra
  Scenario: Stored answer from before the change keeps its pincode
    Given a KRA answer stored before this change with its pincode under "pincode"
    Then the KRA permanent address ends with "- 121001"

  # E13 — Edge case: skipping the lookup needs no date of birth
  @kra
  Scenario: Skipping the lookup without a date of birth
    When I navigate to the new individual KYC page
    And I skip the lookup with PAN "ABCDE1234N" and no date of birth
    Then the KYC with PAN "ABCDE1234N" was saved
    And the KRA registry was not called

  # E17 — Edge case: a KRA address equal to the KYC's (ignoring case and punctuation) matches
  @kra
  Scenario: KRA address matches the KYC
    Given KRA returns the found record
    When I fetch KRA data for the KYC
    And the KYC has the permanent address "12 Lake View Andheri Mumbai Maharashtra India 400053"
    Then the KRA permanent address matches the KYC

  # E19 — Edge case: KRA calls download_pan. Where the live Digio keys are set (staging), KRA goes to live Digio;
  # without them it uses the environment's own account, and production always uses its own (live) account.
  # CKYC isn't covered here: since CKYC 2.0 it calls each fund manager's own CKYC connection.
  @kra
  Scenario: KRA uses live Digio only where its keys are set
    Then without live Digio keys KRA is called at "https://ext.digio.in:444/v3/client/kyc/kra/download_pan"
    And with live Digio keys KRA is called at "https://api.digio.in/v3/client/kyc/kra/download_pan"
    And in production with live Digio keys KRA is called at "https://ext.digio.in:444/v3/client/kyc/kra/download_pan"

  # E21 — Edge case: the FI code is only needed for CKYC (its search, OTP and download send it); KRA never sends it
  @kra
  Scenario: FI code required for CKYC only
    Then the entity has KRA on and no FI code
    And turning on CKYC for the entity without an FI code is refused with "FI code is required to enable CKYC"

  # E22 — Edge case: KRA can only be turned on with a service provider (NDML, CDSL or CAMS); an entity that had KRA
  # on before the setting existed can still be saved
  @kra
  Scenario: KRA service provider required to turn KRA on
    Then turning on KRA without a KRA service provider is refused with "KRA service provider (NDML, CDSL or CAMS) is required to enable KRA"
    And an entity that already has KRA on without a KRA service provider can still be saved
    And the KRA service provider "NSDL" is refused with "must be NDML, CDSL or CAMS"
    And the KRA service provider " cams " is stored as "CAMS"

  # E23 — Edge case: with KRA on but no service provider set, the lookup says so and makes no paid call
  @kra
  Scenario: KRA lookup without a service provider
    Given the entity's KRA service provider is not set
    When I fetch KRA data for the KYC
    Then the fetch fails with "its KRA service provider (NDML, CDSL or CAMS) isn't set"
    And the KRA registry was not called

  # X10 — Error case: Digio says KRA isn't set up on our account. The message doesn't blame the PAN or date of
  # birth, and the answer isn't reused, so the lookup runs again as soon as Digio fixes the account
  @kra
  Scenario: KRA not set up on our Digio account
    Given KRA says our Digio account has no KRA credentials
    When I fetch KRA data for the KYC
    Then the fetch fails with "KRA isn't set up on our Digio account yet, so PAN ABCDE1234F couldn't be checked"
    And the fetch message does not include "Check the PAN"
    And the KRA data status is "Not Configured"
    When I fetch KRA data for the KYC
    Then the KRA registry was called 2 times

  # X1 — Error case: a future date of birth is refused before saving
  @kra
  Scenario: Future date of birth refused
    When I navigate to the new individual KYC page
    And I submit the KYC lookup with PAN "ABCDE1234P" and date of birth "01/01/2099"
    Then the lookup form shows "can't be in the future"
    And no KYC with PAN "ABCDE1234P" was saved

  # X2 — Error case: KRA's ERR-90013 is explained as a DOB mismatch, with KRA's text in brackets
  @kra
  Scenario: KRA date of birth error code
    Given KRA answers with error code "ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE"
    When I fetch KRA data for the KYC
    Then the fetch fails with "but the date of birth doesn't match"
    And the fetch fails with "(KRA said: ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE)"

  # X3 — Error case: re-fetching a found record within 10 minutes says so and makes no call
  @kra
  Scenario: Re-fetch of a found record within 10 minutes
    Given KRA returns the found record
    When I fetch KRA data for the KYC
    And the KRA answer is 2 minutes old
    And I re-fetch the KRA data from its page
    Then I should see the message "KRA was checked less than 10 minutes ago"
    And the KRA registry was called 1 time

  # X4 — Error case: a 400 REQUEST_VALIDATION_FAILED is "rejected", not "not found"
  @kra
  Scenario: KRA rejects the request
    Given KRA rejects the request with code "REQUEST_VALIDATION_FAILED"
    When I fetch KRA data for the KYC
    Then the fetch fails with "KRA rejected the details sent for PAN ABCDE1234F"
    And the fetch message does not include "No KRA record was found"

  # X5 — Error case: a timeout says the registry isn't responding and records Unavailable
  @kra
  Scenario: KRA down
    Given KRA times out
    When I fetch KRA data for the KYC
    Then the fetch fails with "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it."
    And the KRA data status is "Unavailable"

  # X6 — Error case: a record On Hold is explained with its status and code, and is not usable
  @kra
  Scenario: KRA record On Hold
    Given KRA returns the record with status "On Hold" code "003"
    When I fetch KRA data for the KYC
    Then the fetch fails with "KRA has a record for PAN ABCDE1234F, but its status is On Hold, code 003"

  # X9 — Error case: a force from a user without the support role follows the normal reuse rule
  @kra
  Scenario: Non-support force is ignored
    Given KRA returns the found record
    When I fetch KRA data for the KYC
    And I send a forced KRA re-fetch
    Then the KRA registry was called 1 time
    And I should see the message "KRA was checked less than 10 minutes ago"
