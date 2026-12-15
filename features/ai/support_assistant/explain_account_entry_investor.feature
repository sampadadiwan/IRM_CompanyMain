# Support Assistant engine fixes (S-2, review finding 2) — explain_account_entry checks the policy's show? on the entry,
# which for an LP reads the entry's investor. The tool selects only the columns it needs, so it has to select that one:
# without it every LP and advisor got "lookup failed". Worked examples: docs/modules/ai/support_assistant_engine_fixes.md §7
@support_assistant @ai @api
Feature: explain_account_entry for an investor user

  Background:
    Given there is a user "first_name=Meera" for an entity "name=Acme Capital;entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Acme Growth Fund I;currency=INR" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And I have an API token

  # Happy path: an LP is told how the entry on their own folio was produced
  Scenario: An investor explains an entry on their own folio
    Given folio 1 has account entries of "NAV:1000"
    And "Lata" is the investor user of folio 1
    Then "Lata" can have an entry of folio 1 explained through the Support Assistant's tools

  # Not allowed: an entry on another investor's folio reads as not found
  Scenario: An investor cannot explain another folio's entry
    Given folio 2 has account entries of "NAV:700"
    And "Lata" is the investor user of folio 1
    Then "Lata" cannot have an entry of folio 2 explained through the Support Assistant's tools
