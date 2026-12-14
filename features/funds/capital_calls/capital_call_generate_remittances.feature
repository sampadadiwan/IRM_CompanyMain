@funds
Feature: Capital call — Generate Remittances
  Actions › Generate Remittances creates the remittances still missing on a generated call, without
  changing existing ones. Its confirmation says how many will be created. Upload calls never offer it.
  Worked examples H7, H8, E16–E18, X6–X8 in openspec/changes/capital-call-journey-fixes/business-rules.md#3-generate-remittances--phase-1

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the user has role "approver"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Alpha Fund I" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And each investor has a "verified" kyc linked to the commitment
    And the entity's capital call journeys are seeded
    And the fund has capital call template

  # H7 — Happy path: one remittance deleted; the confirmation says 1, it is recreated, the other amounts are unchanged
  Scenario: Generate the one missing remittance
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    And I note the call's remittance amounts
    When I open the call's Actions menu
    Then the Generate Remittances confirmation should read "This will create 1 missing remittance"
    When I generate the missing remittances from the Actions menu
    Then the call should have 4 remittances
    And investor 1 should have exactly one remittance on the call
    And the noted remittance amounts should be unchanged
    And the call's journey current task should be "Generate notices"

  # H8 — Happy path: three remittances deleted; the confirmation says 3
  @rack_test
  Scenario: The confirmation counts several missing remittances
    Given there is a capital call "percentage_called=10"
    And the remittances of investors "1,2,3" on the call are deleted
    When I open the call's Actions menu
    Then the Generate Remittances confirmation should read "This will create 3 missing remittances"

  # E16 — Edge case: nothing is missing; the confirmation says so and confirming creates nothing
  @rack_test
  Scenario: Nothing is missing
    Given there is a capital call "percentage_called=10"
    When I open the call's Actions menu
    Then the Generate Remittances confirmation should read "No remittances are missing"
    When I click Generate Remittances
    Then the call should have 4 remittances

  # E17 — Edge case: two requests before either has run create each missing remittance once
  @rack_test
  Scenario: Requested twice
    Given there is a capital call "percentage_called=10"
    And the remittance of investor 2 on the call is deleted
    When I open the call's Actions menu
    And Generate Remittances is requested twice
    Then the call should have 4 remittances
    And investor 2 should have exactly one remittance on the call

  # E18 — Edge case: an investor excluded from the call is never counted as missing, nor created
  @rack_test
  Scenario: An excluded investor is not missing
    Given there is a capital call "percentage_called=10" excluding investor 1
    When I open the call's Actions menu
    Then the Generate Remittances confirmation should read "No remittances are missing"
    When I click Generate Remittances
    Then investor 1 should have no remittance on the call
    And the call should have 3 remittances

  # X6 — Error case: an upload call's Actions menu has no Generate Remittances
  @rack_test
  Scenario: Upload calls don't offer it
    Given there is a capital call "call_basis=Upload;percentage_called=0"
    When I open the call's Actions menu
    Then the Actions menu should not offer Generate Remittances

  # X7 — Error case: a direct request for an upload call is refused and creates nothing
  @rack_test
  Scenario: Upload call direct request is refused
    Given there is a capital call "call_basis=Upload;percentage_called=0"
    When I open the call's Actions menu
    And I request Generate Remittances directly
    Then I should be told I am not authorised
    And the call should have 0 remittances

  # X8 — Error case: a commitment that can't get a remittance fails; the rest are created; a re-run adds nothing
  @rack_test
  Scenario: Generation fails partway
    Given investor 4's commitment has a zero folio amount
    And there is a capital call "percentage_called=10"
    And the remittance of investor 1 on the call is deleted
    When I open the call's Actions menu
    Then the Generate Remittances confirmation should read "This will create 1 missing remittance"
    When I click Generate Remittances
    Then investor 1 should have exactly one remittance on the call
    And investor 4 should have no remittance on the call
    And my latest alert should say "1 failed"
    When Generate Remittances is requested twice
    Then the call should have 3 remittances
