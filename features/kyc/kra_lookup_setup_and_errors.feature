@kyc
Feature: KRA lookup - request, answer, messages and reuse rule — set-up and KRA errors

  Worked examples: openspec/changes/kra-lookup-phase-1/design.md#worked-examples
  KRA is faked at Kra::Cvl::Gateway#lookup (see features/step_definitions/kyc/kra_lookup_steps.rb).

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"

  # E21 — Edge case: the FI code is only needed for CKYC (its search, OTP and download send it); KRA never sends it
  @kra
  Scenario: FI code required for CKYC only
    Then the entity has KRA on and no FI code
    And turning on CKYC for the entity without an FI code is refused with "FI code is required to enable CKYC"

  # X2 — Error case: an answer stored from Digio with ERR-90013 is still explained as a DOB mismatch
  @kra
  Scenario: Stored Digio date of birth error
    Given the KYC has a KRA answer stored through Digio with error "ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE"
    When I open the KRA step for the KYC
    Then I should see the message "but the date of birth doesn't match"
    And I should see the message "(KRA said: ERR-90013 INVALID DATE OF BIRTH / INCORPORATION DATE)"
    And the KRA registry was not called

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
