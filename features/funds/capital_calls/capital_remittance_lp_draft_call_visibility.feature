@funds
Feature: Capital remittance coverage — an LP sees their own remittance, before and after the call is approved
  Product rule decided 2026-12-08: investors DO see the remittances of a capital call that is not yet
  approved (the call itself stays hidden), and the roll-ups (called amounts) include drafts, so the LP's
  cards equal the LP's list. Call notices go out only on approval.

  Background:
    Given there is a user "first_name=Gita" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is a fund "name=Visibility Fund;currency=INR" for the entity
    And there is an existing investor "" with "1" users
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And there is a capital call "name=Draft Call Q4;percentage_called=20"
    Then the corresponding remittances should be created

  # CC-COV-1 — decided 2026-12-08: an LP sees their own remittance of an unapproved call, in the list and by URL
  Scenario: LP sees their own remittance of an unapproved call
    Given I login as the investor user
    When the investor opens the fund remittances list for remittance coverage
    Then the remittance coverage list should show the call "Draft Call Q4" for the investor folio
    When the investor opens the remittance coverage remittance page by URL
    Then the investor sees the remittance coverage remittance page

  # CC-COV-2 — contrast: once the call is approved the LP sees their own remittance in the list and on its page
  Scenario: LP sees their own remittance once the call is approved
    Given the capital calls are approved
    And I login as the investor user
    When the investor opens the fund remittances list for remittance coverage
    Then the remittance coverage list should show the call "Draft Call Q4" for the investor folio
    When the investor opens the remittance coverage remittance page by URL
    Then the investor sees the remittance coverage remittance page
