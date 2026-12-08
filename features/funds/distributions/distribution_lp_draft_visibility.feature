@funds
Feature: LPs see their own distribution payments, before and after the distribution is approved
  Payments are generated as drafts when a distribution is created. Product rule (decided 2026-12-08):
  an LP DOES see their own payment of a distribution that is not yet approved, in the fund page's
  Distributions list and by its URL; the roll-ups include drafts, so the LP's cards equal the list.
  Payment notices go out only on approval.

  Background:
    Given there is a user "first_name=Gita" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And the user has role "approver"
    And there is a fund "name=Payout Fund;currency=INR" for the entity
    And there is an existing investor "" with "1" users
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor

  # DIST-COV-1 — decided 2026-12-08: an LP sees their own payment of an unapproved distribution, in the list and by URL
  Scenario: An LP sees their own payment of an unapproved distribution
    Given there is a capital distribution "title=Approved Payout;income_cents=100000000;cost_of_investment_cents=0;reinvestment_cents=0;approved=true"
    And there is a capital distribution "title=Draft Payout;income_cents=50000000;cost_of_investment_cents=0;reinvestment_cents=0;approved=false"
    And I login as the investor user
    When I open the Distributions section of the fund page as the investor
    Then the LP distribution list shows "Approved Payout"
    And the LP distribution list shows "Draft Payout"
    When the LP opens their payment of "Draft Payout" by its URL
    Then the LP should see the net payable of their payment of "Draft Payout"

  # DIST-COV-2 — contrast: once the fund approves the distribution on its page, the LP sees their own payment
  Scenario: After approval the LP sees their own payment
    Given there is a capital distribution "title=Draft Payout;income_cents=50000000;cost_of_investment_cents=0;reinvestment_cents=0;approved=false"
    And I am signed in as the current user
    When I open the capital distribution page
    And I open the distribution's Actions menu
    And I click "Approve" in the distribution's Actions menu and confirm
    Then the distribution should be approved by me
    Given I log out
    And I login as the investor user
    When I open the Distributions section of the fund page as the investor
    Then the LP distribution list shows "Draft Payout"
    When the LP opens their payment of "Draft Payout" by its URL
    Then the LP should see the net payable of their payment of "Draft Payout"
