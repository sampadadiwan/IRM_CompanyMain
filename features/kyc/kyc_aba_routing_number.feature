# kyc-aba-routing-number — the LP's US ABA routing number as its own KYC column (user decision 2026-12-09).
# Shown on US deployments only (CURRENT_SITE=US); India's screens, exports and imports never show it. Checked with the
# ABA check digit on every save; guarded like the account number (a change unverifies the KYC and waits for a second
# KYC approver); read by NACHA payout files as the default routing number field.
# Scenarios run as the US server (@kyc_aba) unless they say "this server is the India deployment".
@kyc @kyc_aba
Feature: KYC ABA routing number (US deployments)

  Background:
    Given Im logged in as a user "first_name=Test" for an entity "name=Liberty Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=Hudson LP"

  # H1 — Happy path: the number typed with spaces is saved as 9 digits and shown on the KYC page
  Scenario: ABA routing number entered on the KYC form
    Given the investor "Hudson LP" has the unverified KYC "Hudson LP Fund"
    When I enter the ABA routing number "021 000 021" on the KYC "Hudson LP Fund"
    Then the KYC "Hudson LP Fund" has the ABA routing number "021000021"
    And the KYC page of "Hudson LP Fund" shows the ABA routing number "021000021"

  # X1 — Error case: a number that fails the check digit is refused with the reason, even though fund users' saves
  # skip the other validations
  Scenario: Wrong check digit refused
    Given the investor "Hudson LP" has the unverified KYC "Hudson LP Fund"
    When I enter the ABA routing number "021000022" on the KYC "Hudson LP Fund"
    Then the KYC form says "ABA routing number must be 9 digits with a valid check digit"
    And the KYC "Hudson LP Fund" has the ABA routing number ""

  # E1 — Edge case: India's KYC form and page have no ABA routing number
  Scenario: Hidden on the India deployment
    Given this server is the India deployment
    And the investor "Hudson LP" has the unverified KYC "Hudson LP Fund"
    Then the KYC form of "Hudson LP Fund" has no ABA routing number field
    And the KYC page of "Hudson LP Fund" has no ABA routing number

  # H2 — Happy path: changing a number already on the KYC is a bank change, recorded for a second approver
  Scenario: Changed on the KYC form
    Given the investor "Hudson LP" has the unverified KYC "Hudson LP Fund" with the ABA routing number "021000021"
    When I enter the ABA routing number "026009593" on the KYC "Hudson LP Fund"
    Then the KYC "Hudson LP Fund" has the ABA routing number "026009593"
    And the latest bank change of the KYC "Hudson LP Fund" says "ABA routing number 021000021 → 026009593"

  # H3 — Happy path: a verified KYC can't be edited on the form, so its number changes through an Update Only
  # import; the change unverifies the KYC until a second approver verifies it
  Scenario: Changed on a verified KYC by import
    Given the investor "Hudson LP" has the verified KYC "Hudson LP Fund" with the ABA routing number "021000021"
    When I upload a KYC sheet updating "Hudson LP Fund" with the ABA routing number "026009593"
    Then the KYC "Hudson LP Fund" has the ABA routing number "026009593"
    And the KYC "Hudson LP Fund" is not verified any more
    And the latest bank change of the KYC "Hudson LP Fund" says "ABA routing number 021000021 → 026009593"

  # E2 — Edge case: a first ABA number on a verified KYC is a bank change too (every verified US KYC starts blank,
  # so this is how the number would otherwise reach a payout file unchecked)
  Scenario: First filled on a verified KYC
    Given the investor "Hudson LP" has the verified KYC "Hudson LP Fund" with the ABA routing number ""
    When I upload a KYC sheet updating "Hudson LP Fund" with the ABA routing number "021000021"
    Then the KYC "Hudson LP Fund" is not verified any more
    And the latest bank change of the KYC "Hudson LP Fund" says "ABA routing number none → 021000021"

  # E3 — Edge case: an imported number Excel read as 21000021 gets its leading zero back
  Scenario: Imported from a KYC sheet
    Given the investor "Hudson LP" has the unverified KYC "Hudson LP Fund"
    When I upload a KYC sheet updating "Hudson LP Fund" with the ABA routing number 21000021 as a number
    Then the KYC "Hudson LP Fund" has the ABA routing number "021000021"

  # E4 — Edge case: India's import ignores the column (no value, and no custom field made from it)
  Scenario: Import ignores the column on the India deployment
    Given this server is the India deployment
    And the investor "Hudson LP" has the unverified KYC "Hudson LP Fund"
    When I upload a KYC sheet updating "Hudson LP Fund" with the ABA routing number 21000021 as a number
    Then the KYC "Hudson LP Fund" has the ABA routing number ""
    And the KYC "Hudson LP Fund" has no custom field "aba_routing_number"
