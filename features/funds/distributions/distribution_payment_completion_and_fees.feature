@funds
Feature: Distribution payments - completing one payment, and recomputing fees
  A single payment can be marked completed from its own page (Actions > Mark Payment Completed). On an
  unapproved distribution that must be refused, exactly as the bulk Mark Payments Completed already is
  (capital_distribution_fixes.feature X2). Recompute Fees re-applies the distribution's fee lines to
  every payment, so a fee line added after generation must move each payment's net payable.
  Coverage report: distributions.md gaps 3 and 6.

  Background:
    Given there is a user "first_name=Gita" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the user has role "approver"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Growth Fund II;currency=INR" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor

  # DIST-COV-3 — a single payment cannot be completed while its distribution is unapproved; Distributed stays 0
  Scenario: Marking one payment completed is refused for an unapproved distribution
    Given there is a capital distribution "title=Q3 Payout;income_cents=300000000;cost_of_investment_cents=0;reinvestment_cents=0;approved=false"
    And I am signed in as the current user
    When I try to mark the first payment of the distribution completed from its page
    Then that distribution payment should not be completed
    And the distribution's completed amount should be 0

  # DIST-COV-4 — contrast: on an approved distribution the same action completes the payment and rolls up its net
  Scenario: Marking one payment completed works on an approved distribution
    Given there is a capital distribution "title=Q3 Payout;income_cents=300000000;cost_of_investment_cents=0;reinvestment_cents=0;approved=true"
    And I am signed in as the current user
    When I try to mark the first payment of the distribution completed from its page
    Then that distribution payment should be completed
    And the distribution's completed amount should equal that payment's net payable

  # DIST-COV-5 — Recompute Fees after adding an Expense fee line: each 50% folio goes 1,00,000 - 500 tax = 99,500 -> 99,250
  Scenario: Recompute Fees applies a fee line added after the payments were generated
    Given there is a AccountEntry for distribution "name=TDS;reporting_date=2026-06-01;entry_type=Tax;amount_cents=50000"
    And there is a AccountEntry for distribution "name=Admin Expense;reporting_date=2026-06-01;entry_type=Expense;amount_cents=25000"
    And there is an approved distribution "Q2 Payout" of income 200000 dated "2026-06-30" with a "Tax" fee line for "TDS"
    Then every payment of the distribution should have a net payable of 99500
    Given I am signed in as the current user
    When I add an "Expense" fee line for "Admin Expense" on the distribution's edit form
    And I open the capital distribution page
    And I open the distribution's Actions menu
    And I click "Recompute Fees" in the distribution's Actions menu and confirm
    Then every payment of the distribution should show a net payable of 99250 on its page
    And the distribution's net payable total should be 198500
