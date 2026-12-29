@funds @debt
Feature: Loan values and write-offs
  A loan the fund expects less from is valued lower. Money lost for good is written off, and the holding shows the loss.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H56 — Happy path: ₹1.60 cr of ₹4.00 cr is 40%, and the fund's loans are worth 10.00 + 5.70 + 1.60 = ₹17.30 cr
  Scenario: H56 Value reduced
    Given Nila has its sample loan
    And Kaveri has its sample loan
    And Orion has its sample loan at face value
    And Alpha Growth Fund holds 1000 units of the same loan
    When I open Change value for Orion Textiles
    And I type the new value 16000000
    Then the value goes from "₹4,00,00,000.00" to "₹1,60,00,000.00", expecting "40%" back
    And the value popup lists "Alpha Credit Fund I, Alpha Growth Fund"
    When I send it for approval, because "Only the stock can be recovered"
    Then the holding of Orion Textiles is worth 40000000
    When Rahul approves the "value" decision
    Then the holding of Orion Textiles is worth 16000000
    And the fund's loans are worth 173000000
    And the loan still owes 40000000
    And Alpha Growth Fund's units are worth 40000

  # X36 — Error case
  Scenario: X36 No reason
    Given Orion has its sample loan at face value
    When I open Change value for Orion Textiles
    And I type the new value 16000000
    And I send it for approval without a reason
    Then the decision is refused with "Say why the value is changing"
    And the holding of Orion Textiles is worth 40000000

  # The earlier date would save a price that changes nothing, as the later one is still used
  Scenario: A value dated before one already saved is refused
    Given Orion has its sample loan
    When I open Change value for Orion Textiles
    And I type the new value 12000000
    And I date it "30/03/2027"
    And I send it for approval, because "Only the stock can be recovered"
    Then the decision is refused with "A value dated 31/03/2027 is already saved. Use that date or a later one"

  # H57 — Happy path, the loan and its holding. The loss rate and recovery rate are proved with the fund's ratios
  Scenario: H57 Settled for part, and the rest written off
    Given the fund already holds "Preference shares" of "Zephyr Mills"
    And Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    And I note the figures of the holding in "Zephyr Mills"
    When I open Record receipt for Orion Textiles
    And I enter cash 16000000 and TDS 0
    And I choose that the money is "Part of a settlement"
    Then the receipt preview says "₹1,60,00,000.00 is principal"
    And the receipt preview says "₹54,00,000.00 stays overdue"
    When I save the receipt
    Then the loan still owes 24000000
    And the loan made no income
    When I open Write off for Orion Textiles
    Then the write-off popup says "₹54,00,000.00 of unpaid interest and fees is given up"
    And the write-off popup says "Loss on the holding: ₹2,40,00,000.00"
    When I send it for approval, because "Settled at 40%"
    And Rahul approves the "write_off" decision
    Then the loan is closed, owing nothing, with 3 payments written off
    And the holding has units for 0
    And the holding has a realised gain of -24000000
    And the loan made no income
    And the holding in "Zephyr Mills" has not changed
    # The sale is the loan's own (X20)
    When I open the sale the receipt made
    Then the sale says it came from a write-off, and offers no Edit or Delete
    When I try to delete the sale by direct request
    Then the holding has units for 0
    # The write-off counted on this receipt
    When I try to reverse the receipt of "31/03/2027"
    Then the reversal is refused with "Part of the loan was written off on 31/03/2027, after this receipt"

  # H57 — an approver takes it back
  Scenario: Write-off undone
    Given Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    When I open Write off for Orion Textiles
    And I send it for approval, because "Borrower wound up"
    And Rahul approves the "write_off" decision
    Then the loan is closed, owing nothing, with 3 payments written off
    When Rahul undoes the write-off, because "Approved for the wrong loan"
    Then the loan still owes 40000000
    And "Orion Textiles" has 5400000 overdue
    And the holding has units for 40000000
    And the holding has no realised gain
    And the holding of Orion Textiles is worth 16000000
    And no payment is written off

  # H57 — money after a write-off
  Scenario: Recovery after a write-off
    Given Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    When I open Write off for Orion Textiles
    And I send it for approval, because "Borrower wound up"
    And Rahul approves the "write_off" decision
    And I open Record recovery for Orion Textiles
    And I enter cash 1000000 and TDS 0
    Then the receipt preview says "₹10,00,000.00 is added to the fund’s income, labelled Recovery."
    When I save the recovery
    Then the loan made income of 1000000 tagged Actual
    And the income is labelled Recovery
    And the loan is closed, owing nothing, with 3 payments written off
    When Rahul tries to undo the write-off
    Then undoing is refused with "Reverse that receipt first"
    When I reverse the last receipt, because "Belongs to another borrower"
    Then the loan made no income
    And the loan is closed, owing nothing, with 3 payments written off

  # The units left keep the ₹1.60 cr the whole loan was worth, instead of falling to ₹0.64 cr
  Scenario: Part written off, then undone
    Given Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    When I open Write off for Orion Textiles
    And I type the principal to write off 24000000
    Then the write-off popup says "The loan stays open"
    When I send it for approval, because "The bank keeps 60%"
    And Rahul approves the "write_off" decision
    Then the loan still owes 16000000
    And "Orion Textiles" has 5400000 overdue
    And the holding has units for 16000000
    And the holding of Orion Textiles is worth 16000000
    When Rahul undoes the write-off, because "Approved too early"
    Then the loan still owes 40000000
    And the holding has units for 40000000
    And the holding of Orion Textiles is worth 16000000

  Scenario: Only a loan in default can be settled or written off
    Given Kaveri has its sample loan
    When I open Record receipt for Kaveri Logistics
    Then I am not asked whether the money is a settlement
    When I send a settlement of 1000000 by direct request
    Then the page says "Only a loan in default can be settled for less than is owed"
    And 0 receipts are recorded
    When I ask to write off 1000000 of the loan by direct request
    Then the page says "Mark it as Default first"
    And the loan still owes 60000000

  # Default alone changes nothing about how money is used
  Scenario: An ordinary receipt on a loan in default still pays interest first
    Given Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    When I open Record receipt for Orion Textiles
    And I enter cash 4000000 and TDS 0
    Then the receipt preview says "₹40,00,000.00 is added to the fund’s income"
    When I save the receipt
    Then the loan made income of 4000000 tagged Actual
    And the holding has units for 40000000
    And "Orion Textiles" has 1400000 overdue

  # The ordinary form only points to the loan; for any other company it is as it was
  Scenario: The Valuations form points to the loan
    Given Orion has its sample loan
    And the fund already holds "Preference shares" of "Zephyr Mills"
    When I open the Valuations form for "Orion Textiles"
    Then it points to the loan "18% term loan"
    When I open the Valuations form for "Zephyr Mills"
    Then it says nothing about loans
