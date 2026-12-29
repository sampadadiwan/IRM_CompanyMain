# The firm's staff hear of an expression of interest that an investor sent.
# IDs: openspec/changes/us-spv-vehicle-and-conversion/business-rules.md section 4
@funds
Feature: New interest notification

  Background:
    Given Im logged in as a user "first_name=Ira" for an entity "name=Artha;entity_type=Investment Fund;enable_inv_opportunities=true"
    And the user has role "company_admin"
    And there is an investment_opportunity "company_name=Alpha IO"
    And there is an LP "Patel Family" of the opportunity with a signed-up user
    And the firm also employs "Omar" tagged "Operations", "Ines" tagged "IO,Kpi" and "Lee", who has left

  # H15 — Happy path: only the staff tagged IO are told; "Operations" merely contains those letters
  Scenario: H15 the staff tagged IO are told in the bell and by email
    When the LP sends an EOI of 2000000 from the Express Interest button
    Then only "Ines" is told of the new interest of "Patel Family" in "Alpha IO"
    And "Ines" sees the new interest in her notifications and it opens the EOI

  # E23 — Edge case: nobody is tagged
  Scenario: E23 with nobody tagged IO every active employee is told
    Given "Ines" is no longer tagged
    When the LP sends an EOI of 2000000 from the Express Interest button
    Then only "Ira, Ines, Omar" are told of the new interest of "Patel Family" in "Alpha IO"

  # E24 — Edge case: staff recorded it themselves
  Scenario: E24 an interest recorded by staff tells nobody
    When I add an EOI of 2000000 from the opportunity's Interests tab
    Then nobody is told of a new interest
