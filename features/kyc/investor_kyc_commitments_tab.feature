@kyc
Feature: KYC page — Commitments tab and the "KYC verified" popup
  A KYC page lists the commitments linked to that KYC (capital_commitments.investor_kyc_id) on a Commitments
  tab. Verifying the KYC lands on that tab with a "KYC verified" popup, because a verified KYC is what lets
  those commitments generate their agreements (CapitalCommitmentPolicy#generate_documentation?).
  For instance, a KYC linked to folio F-12 in "Growth Fund" → Verify → ?tab=commitments-tab, popup card
  "Growth Fund · Folio F-12" with an Open commitment button.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_kycs=true"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And AML is not enabled for the entity
    And there is an individual KYC for the investor "full_name=Ravi Kumar"

  @rack_test
  Scenario: The Commitments tab lists only the commitments linked to the KYC
    Given the KYC is linked to a commitment with folio "F-12" in fund "Growth Fund"
    And the investor has another commitment with folio "F-99" not linked to the KYC
    When I open the KYC page
    Then the KYC page should have a "Commitments" tab
    And the KYC's commitments list should show folio "F-12"
    And the KYC's commitments list should not show folio "F-99"

  @rack_test
  Scenario: Verifying the KYC opens the Commitments tab with a popup listing its commitments
    Given the KYC is linked to a commitment with folio "F-12" in fund "Growth Fund"
    When I open the KYC page
    And I click Verify on the KYC page
    Then the KYC should be verified
    And I should be on the KYC page with tab "commitments-tab"
    And the KYC verified popup should say "Ravi Kumar's KYC is verified"
    And the KYC verified popup should list "Growth Fund · Folio F-12" with an Open commitment link

  @rack_test
  Scenario: Verifying a KYC with no commitments says none are linked yet
    When I open the KYC page
    And I click Verify on the KYC page
    Then the KYC should be verified
    And the KYC verified popup should say "No commitments are linked to this KYC yet"

  @rack_test
  Scenario: The popup shows only once, straight after Verify
    Given the KYC is linked to a commitment with folio "F-12" in fund "Growth Fund"
    When I open the KYC page
    And I click Verify on the KYC page
    And I open the KYC page
    Then there should be no KYC verified popup

  @rack_test
  Scenario: UnVerify does not show the popup or switch tabs
    Given the KYC is linked to a commitment with folio "F-12" in fund "Growth Fund"
    When I open the KYC page
    And I click Verify on the KYC page
    And I click UnVerify on the KYC page
    Then the KYC should not be verified
    And there should be no KYC verified popup
    And I should be on the KYC page without a tab
