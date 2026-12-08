@javascript @funds
Feature: Capital distribution form as a guided wizard
  New and edit distribution share one four-step wizard: What to Expect, Distribution Details,
  Amounts & Unit Prices, Fees & Status. The Classic Form toggle shows every step at once.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
    Given the user has role "company_admin"
    Given there is a fund "name=Wizard Fund;currency=INR" for the entity
    Given there is an existing investor "name=Investor 1"
    Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor

  Scenario: A distribution is created by stepping through the wizard, and its amounts are locked on edit
    When I open the new Capital Distribution wizard for "Wizard Fund"
    Then the distribution wizard shows step "1. What to Expect"
    When I start the distribution wizard
    And I enter the distribution title "Wizard Distribution" and date "2026-03-31" and go to the next step
    Then the distribution wizard shows step "3. Amounts & Unit Prices"
    When I enter the distribution income "500000" and go to the next step
    Then the distribution wizard shows step "4. Fees & Status"
    When I save the distribution from the wizard
    Then the capital distribution "Wizard Distribution" is saved with income "500000"
    When I open the distribution's edit wizard at the amounts step
    Then the distribution income field is read-only

  Scenario: A unit type with a space gets a valid unit price field its label points to
    Given there is a fund "name=Class Fund;currency=INR;unit_types=Class A,Class B" for the entity
    When I open the new Capital Distribution wizard for "Class Fund"
    And I start the distribution wizard
    And I enter the distribution title "Class Distribution" and date "2026-03-31" and go to the next step
    Then the distribution wizard shows step "3. Amounts & Unit Prices"
    And the unit price fields "Class A, Class B" have ids "class_a_unit_price, class_b_unit_price"
