@funds
Feature: Capital call Approve with long warnings
  Approving a call whose approval checks name many investors ends on the call page, never an error page.
  The message after Approve is at most 500 characters; short messages are shown in full.
  Worked examples H1, H2, X1, X2, X3 in openspec/changes/capital-call-approve-flash-overflow/design.md#worked-examples

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the user has role "approver"
    And the default validation rules are seeded
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital call "{'First Close':'100'}" for the fund

  # H1 — Happy path: a short warning (3 investors) is shown in full after Approve
  @rack_test
  Scenario: A short warning is shown in full after Approve
    Given the capital call has remittances without a generated notice for 3 investors
    When I approve the capital call directly
    Then the call should be approved
    And the page message starts with "Capital call was successfully approved. Warning: Call notices have not been generated for: Bulk Investor 01, Bulk Investor 02, Bulk Investor 03."
    And the page message is not cut short

  # H2 — Happy path: long warnings (24 investors) still approve, with a message of at most 500 characters
  @rack_test
  Scenario: Long warnings approve the call with a bounded message
    Given the capital call has remittances without a generated notice for 24 investors
    When I approve the capital call directly
    Then the call should be approved
    And the page message starts with "Capital call was successfully approved. Warning: Call notices have not been generated for: Bulk Investor 01,"
    And the page message is at most 500 characters

  # X1 — Error case: confirming the Review Before Approving dialog on a call with long warnings shows no error page
  Scenario: Confirming the dialog on a call with long warnings does not fail
    Given the capital call has remittances without a generated notice for 24 investors
    When I open the call page
    And I click Approve in the call's Actions menu
    And I confirm the dialog
    Then the call should be approved
    And the page message is at most 500 characters
    And the page message is cut short

  # X2 — Error case: the entity's own 5,000-character wording of the check is cut to 500 after Approve
  @rack_test
  Scenario: A very long entity wording of the warning is cut after Approve
    Given the capital call has remittances without a generated notice for 3 investors
    And the entity rewords "capital_call_notices_not_generated" to 5000 characters as a "warning"
    When I approve the capital call directly
    Then the call should be approved
    And the page message is at most 500 characters
    And the page message is cut short

  # X3 — Error case: the entity made the check a blocker; a direct Approve is refused with a bounded message
  @rack_test
  Scenario: A warning turned into a blocker refuses a direct Approve with a bounded message
    Given the capital call has remittances without a generated notice for 24 investors
    And the entity rewords "capital_call_notices_not_generated" to 5000 characters as a "blocker"
    When I approve the capital call directly
    Then the capital call should still be unapproved
    And the page message is at most 500 characters
    And the page message is cut short
