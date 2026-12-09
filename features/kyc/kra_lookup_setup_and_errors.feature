@kyc
Feature: KRA lookup - request, answer, messages and reuse rule — set-up and KRA errors

  Worked examples: openspec/changes/kra-lookup-phase-1/design.md#worked-examples
  KRA is faked below KycVerify#get_kra_pan_response, so the real request body is built and recorded.

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"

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

  @kra
  Scenario: CVL refuses the KRA login configured in Digio's KRA Hub
    Given CVL refuses the KRA login configured in Digio's KRA Hub
    When I fetch KRA data for the KYC
    Then the fetch fails with "KRA isn't set up on our Digio account yet, so PAN ABCDE1234F couldn't be checked"
    And the fetch fails with "WEBERR-001: INVALID USER ID / POSCODE / PASSWORD / ACCESS PRIVILEGE NOT SET"
    And the fetch message does not include "isn't responding"
    And no exception text is shown to the user
    And the KRA data status is "Not Configured"
    When I fetch KRA data for the KYC
    Then the KRA registry was called 2 times

  # X2 — Error case: KRA's ERR-90013 is explained as a DOB mismatch, with KRA's text in brackets
  @kra
  Scenario: KRA date of birth error code
    Given KRA answers with error code "ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE"
    When I fetch KRA data for the KYC
    Then the fetch fails with "but the date of birth doesn't match"
    And the fetch fails with "(KRA said: ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE)"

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
