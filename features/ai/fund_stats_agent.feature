@ai
Feature: Fund Stats Agent
  The Fund Stats Agent emails each fund's statistics for the current period. The funds list's
  "Run Fund Stats Agent" button used to run for no fund at all (it sent the firm's id with no
  target type), and the "new in period" figures counted from the period's LAST day, so a
  mid-month run always reported zero. The period now runs from its first day to its last.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And there is a fund "name=Stats Fund;currency=INR" for the entity
    And the Fund Stats Agent is set up for the entity, sending to "stats@example.com"

  # FS-H1 — Happy path: the funds list button runs the agent, and this month's commitment is counted
  # while one from an earlier year is not
  Scenario: FS-H1 Running from the funds list emails this period's new commitments
    Given the fund "Stats Fund" has a commitment for "Asha Capital" dated today
    And the fund "Stats Fund" has a commitment for "Old Ventures" dated "2020-01-15"
    When I run the Fund Stats Agent from the funds list
    Then the fund stats email to "stats@example.com" shows "New Commitments (Month)" as "1"
    And the fund stats email to "stats@example.com" covers the current month

  # FS-E1 — Edge case: a Year period widens the window to 1 January, so a commitment dated earlier
  # this year is counted too
  Scenario: FS-E1 A Year period counts from 1 January
    Given the Fund Stats Agent reporting period is "Year"
    And the fund "Stats Fund" has a commitment for "Asha Capital" dated today
    And the fund "Stats Fund" has a commitment for "Jan Partners" dated 1 January this year
    When I run the Fund Stats Agent from the funds list
    Then the fund stats email to "stats@example.com" shows "New Commitments (Year)" as "2"
