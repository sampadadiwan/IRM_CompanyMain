@funds @security @debt
Feature: Loans — who can see and change them
  Loans follow the fund: the firm's own staff who can see it. Everyone else is refused at the address itself.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1 (X14–X17)

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And "Kaveri Logistics" has the approved loan "16% loan" of 60000000 from "2026-05-14" to "2029-05-14" at 16

  Scenario: X14 X15 Someone from another firm is refused
    Given I am working on loans as Vikram
    When I ask for the loan's address
    Then I am refused and see nothing of "Kaveri Logistics"
    When I add a note to the loan by direct request
    Then the loan has no notes

  Scenario: X16 An investor in the fund is refused
    Given I am working on loans as Leela
    When I ask for the loan's address
    Then I am refused and see nothing of "Kaveri Logistics"
    When I ask for the Loans screen's address
    Then I am refused and see nothing of "Kaveri Logistics"

  Scenario: X17 Read-only staff can look but not lend
    Given I am working on loans as Dev
    When I ask for the loan's address
    Then I see "Kaveri Logistics"
    And I am not offered Record draw
    When I send a draw of 10000000 directly
    Then nothing was lent
