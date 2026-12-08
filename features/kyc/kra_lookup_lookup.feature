@kyc
Feature: KRA lookup - request, answer, messages and reuse rule — looking up a KRA record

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

  # X1 — Error case: a future date of birth is refused before saving
  @kra
  Scenario: Future date of birth refused
    When I navigate to the new individual KYC page
    And I submit the KYC lookup with PAN "ABCDE1234P" and date of birth "01/01/2099"
    Then the lookup form shows "can't be in the future"
    And no KYC with PAN "ABCDE1234P" was saved
