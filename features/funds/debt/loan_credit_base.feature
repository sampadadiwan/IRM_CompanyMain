@funds @debt
Feature: Loans: credit decisions, who takes them and where they show
  CapHive suggests, a person decides, and an approver agrees. What each decision does to a loan has its own feature.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H59
  Scenario: H59 A breached covenant is listed after the overdue loans
    Given the Alpha Credit Fund loans
    And "Kaveri Logistics" failed its covenant "Net debt" with 4.3 against at most 4.0
    When I open the loans Overview
    Then what needs attention is:
      | Borrower         | Says                                          | Button          |
      | Orion Textiles   | 200 days overdue · ₹54,00,000.00              | Record receipt  |
      | Kaveri Logistics | 45 days overdue · ₹24,00,000.00               | Record receipt  |
      | Kaveri Logistics | Net debt is 4.3x, the most allowed is 4.0x    | Review covenant |
      | Vela Solar       | New loan terms · ₹8,00,00,000.00              | Review terms    |
      | Nila Foods       | Due tomorrow · ₹35,00,000.00                  | Record receipt  |
    When I show only the "Credit" that need attention
    And I choose Review covenant for "Kaveri Logistics"
    Then the Credit tab of "Kaveri Logistics" is open

  # X35
  Scenario: X35 Someone without the Approver role can't approve, not even by direct request
    Given Orion has its sample loan at the start of its default
    And I am working on loans as Anita
    When I ask for Default on the loan, because "90 days overdue"
    Then the decision waits for approval
    And I can't approve it, because "Only users with the Approver role can approve this"
    When I send "approve" for the decision by direct request
    Then the decision is still "requested" and the loan is still "performing"

  Scenario: An approver sees who asked and why, and approves on the Credit screen
    Given Orion has its sample loan at the start of its default
    And Anita asked for Default on the loan, because "90 days overdue"
    And I am working on loans as Meera
    When I open the Credit screen
    And I review the decision and choose Approve
    Then the decision is still "approved" and the loan is still "default"
    And the loan History says "Default approved"

  Scenario: Of two approvers the second reads who was first, and nothing happens twice
    Given Orion has its sample loan at the start of its default
    And Anita asked for Default on the loan, because "90 days overdue"
    And I am working on loans as Meera
    When I open the Credit tab and review the decision
    And Rahul approves the decision meanwhile
    And I choose Approve in the popup
    Then the popup answers "Default is already approved by Rahul Rao"
    And the loan has 1 approved decision

  Scenario: Rejecting needs a reason, and the loan stays as it was
    Given Orion has its sample loan at the start of its default
    And Anita asked for Default on the loan, because "90 days overdue"
    And I am working on loans as Meera
    When I open the Credit tab and review the decision
    And I choose Reject in the popup
    Then the popup answers "Give a reason"
    When I reject it in the popup, because "The borrower paid this morning"
    Then the decision is still "rejected" and the loan is still "performing"

  # The unique key, and the cause of a suggestion
  Scenario: A dismissed suggestion isn't made again for the same cause
    Given Orion has its sample loan at the start of its default
    And CapHive suggested Watch on the loan for the cause "test:2026-09-12"
    When I open the Credit tab and review the decision
    And I dismiss it in the popup, because "The payment is on its way"
    Then the decision is still "dismissed" and the loan is still "performing"
    And CapHive can't suggest Watch again for the cause "test:2026-09-12"
    But CapHive can suggest Watch for the cause "test:2026-12-12", once

  Scenario: No money is lent on a loan in default
    Given "Orion Textiles" has the approved loan "18% term loan" of 40000000 from "2026-06-12" to "2029-06-12" at 18
    And 20000000 was lent on "2026-06-12"
    And the loan is in default
    When I ask for the loan's address
    Then I am not offered Record draw
    When I send a draw of 10000000 directly
    Then the loan still has 1 draw

  Scenario: The loan settings change after how many days Default is suggested
    When I open the Credit screen
    And I set Default to be suggested after 400 days
    Then the loan settings are refused with "must be a whole number from 1 to 365"
    When I set Default to be suggested after 60 days
    Then the fund suggests Default after 60 days

  Scenario Outline: <who> can't ask for a decision by direct request
    Given Orion has its sample loan at the start of its default
    And I am working on loans as <who>
    When I ask for Default by direct request
    Then the loan has no decisions
    When I ask for the address of the Credit screen
    Then the Credit screen is <answer>

    Examples:
      | who    | answer                    |
      | Dev    | shown, without Settings   |
      | Vikram | refused                   |
      | Leela  | refused                   |

  Scenario: Another firm can't touch a decision, a setting or a covenant result
    Given Orion has its sample loan at the start of its default
    And Anita asked for Default on the loan, because "90 days overdue"
    And I am working on loans as Vikram
    When I send every step for the decision by direct request
    Then the decision is still "requested" and the loan is still "performing"
    When I change the loan settings to 5 days by direct request
    Then the fund suggests Default after 90 days
