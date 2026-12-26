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

  # X39 — Error: preparing a close isn't approving it
  Scenario: X39 Someone without the Approver role can't approve a close
    Given 60000000 was lent on "2026-05-14"
    And the loan is valued at 100% on "2027-03-31"
    And I am working on loans as Anita
    And Anita has sent the close for approval
    When I approve the close by direct request
    Then the period stays open

  Scenario Outline: X14 X16 Period close is refused to people outside the firm
    Given I am working on loans as <who>
    When I ask for the Period close screen's address
    Then I am refused and see nothing of "Kaveri Logistics"

    Examples:
      | who    |
      | Vikram |
      | Leela  |

  # X44 — business-rules.md#7-fund-borrowing-and-compliance--phase-6
  Scenario: X44 A compliance result of a loan limit is refused without Compliance access
    Given 60000000 was lent on "2026-05-14"
    And the fund's borrower limit was checked
    And I am working on loans as Dev
    And Dev has no Compliance access
    When I ask for the result's address
    Then the result is not shown

  Scenario Outline: <who> can't reach or change the fund's borrowing
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-04-20"
    And I am working on loans as <who>
    When I ask for the Borrowing address
    Then I am refused and see nothing of "HDFC Bank"
    When I send a draw, a repayment, a reversal and a new limit for "HDFC Bank" directly
    Then nothing changed on the facility "HDFC Bank"

    Examples:
      | who    |
      | Vikram |
      | Leela  |

  Scenario: Read-only staff can look at the borrowing but not change it
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-01", to repay by "2027-04-20"
    And I am working on loans as Dev
    When I ask for the Borrowing address
    Then I see "HDFC Bank"
    And nothing can be recorded here
    When I send a draw, a repayment, a reversal and a new limit for "HDFC Bank" directly
    Then nothing changed on the facility "HDFC Bank"
