@funds @debt
Feature: Loan ratios
  Compute Ratios also works out the standard loan ratios of a fund with loans, each with the loans behind it. The
  Overview's cards use the same definitions, and investors never see them.
  Worked examples: openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I
    And I am working on loans as Meera

  # H58. Average life is (10.00 x 732 days + 6.00 x 959 + 4.00 x 804) / 365 / 20.00 = 2.23 years on these loans' dates
  Scenario: H58 The standard loan ratios of a fund
    Given the Alpha Credit Fund loans
    And "Orion Textiles" is in default from "2026-12-11"
    When I compute the fund's ratios for "31/03/2027"
    Then the loan ratios are:
      | Average coupon        | 15.4%     |
      | Running yield         | 13.6%     |
      | PIK share             | 0%        |
      | Collection efficiency | 45%       |
      | At risk 30+ days      | 50%       |
      | At risk 90+ days      | 20%       |
      | Non-accrual share     | 20%       |
      | Loss rate             | 0%        |
      | Recovery rate         | n/a       |
      | Average life          | 2.2 years |
      | Largest borrower      | 50%       |
      | Average spread        | n/a       |
      | Distribution yield    | n/a       |
    And the Ratios list shows "Running yield" as "13.6%"
    # A second run replaces the first
    When I compute the fund's ratios for "31/03/2027"
    Then there is one "Running yield" ratio

  # H60, H62
  Scenario: H60 H62 The Overview's cards say what the saved ratios say
    Given the Alpha Credit Fund loans
    And "Orion Textiles" is in default from "2026-12-11"
    When I compute the fund's ratios for "31/03/2027"
    And I open the loans Overview
    Then the loan cards show:
      | Running yield    | 13.6%         |
      | At risk 90+      | 20%           |
      | Accrued interest | ₹46,74,594.26 |
    And the "Running yield" and "At risk 90+" cards say the same as the saved ratios
    And the "Running yield" card explains "Yearly interest on loans still earning (₹2,36,00,000.00) divided by fair value of all loans (₹17,30,00,000.00), on 31/03/2027."

  # H61
  Scenario: H61 How it's worked out names the loans behind a ratio
    Given the Alpha Credit Fund loans
    And "Orion Textiles" is in default from "2026-12-11"
    When I compute the fund's ratios for "31/03/2027"
    And I open the "Running yield" ratio
    Then its working is:
      | Yearly interest on loans still earning | ₹2,36,00,000.00  |
      | ÷ Fair value of all loans              | ₹17,30,00,000.00 |
      | Running yield                          | 13.6%            |
    And the loans behind it are:
      | Loan             | Yearly interest | Fair value       | Interest counted?                                |
      | Kaveri Logistics | ₹96,00,000.00   | ₹5,70,00,000.00  | Counted 45 days overdue, still earning           |
      | Nila Foods       | ₹1,40,00,000.00 | ₹10,00,00,000.00 | Counted                                          |
      | Orion Textiles   | ₹72,00,000.00   | ₹1,60,00,000.00  | Not counted In non-accrual since 11/12/2026      |
    # The assistant tells the same story
    When Meera asks the assistant to explain the "Running yield" ratio
    Then the ratio is explained as "₹23,600,000.00 / ₹173,000,000.00 = 13.6%"
    And the ratio is explained as "In non-accrual since 11/12/2026"

  # H57: ₹2.40 cr lost of the ₹25.00 cr ever lent, Tara Pharma's repaid ₹5.00 cr included; ₹1.60 cr back of ₹4.00 cr
  Scenario: H57 A settlement and a write-off set the loss rate and the recovery rate
    Given Nila has its sample loan
    And Kaveri has its sample loan
    And Tara Pharma has repaid its loan in full
    And Orion has its sample loan
    And "Orion Textiles" is in default from "2026-12-11"
    When I open Record receipt for Orion Textiles
    And I enter cash 16000000 and TDS 0
    And I choose that the money is "Part of a settlement"
    And I save the receipt
    And I open Write off for Orion Textiles
    And I send it for approval, because "Settled at 40%"
    And Rahul approves the "write_off" decision
    And I compute the fund's ratios for "31/03/2027"
    Then the loan ratios include:
      | Loss rate     | 9.6% |
      | Recovery rate | 40%  |
    When I open the "Loss rate" ratio
    Then its working is:
      | Written off or forgiven, less money received after a write-off | ₹2,40,00,000.00  |
      | ÷ Total ever lent                                    | ₹25,00,00,000.00 |
      | Loss rate                                            | 9.6%             |

  # E51
  Scenario: E51 Nothing fell due this quarter
    Given "Nila Foods" has a loan of 10000000 lent on "2026-04-01" that pays only on "2029-04-01"
    When I compute the fund's ratios for "31/03/2027"
    Then the loan ratios include:
      | Collection efficiency | n/a       |
      | PIK share             | n/a       |
      | Average life          | 2.0 years |
    When I open the "Collection efficiency" ratio
    Then its page says "Payments due this quarter is zero, so there is nothing to measure."

  # E52
  Scenario: E52 The loan ratios ignore an equity stake, and the fund's IRR counts it
    Given the Alpha Credit Fund loans
    When I compute the fund's ratios for "31/03/2027"
    And I note the loan ratios and the fund's portfolio IRR
    And the fund buys 10000000 of "Equity shares" in "Zephyr Mills"
    And I compute the fund's ratios for "31/03/2027"
    Then the loan ratios are the same as before
    And the fund's portfolio IRR is not, and "Zephyr Mills" has an IRR of its own
    When I open the "Average coupon" ratio
    Then its page doesn't mention "Zephyr Mills"

  # E53. The fund's other ratios stop on the same missing valuation, as they always have
  Scenario: E53 A missing value is said, never guessed
    Given the Alpha Credit Fund loans
    And "Kaveri Logistics" has no value
    When the fund's ratios for "31/03/2027" stop because "No valuation found"
    Then the loan ratios include:
      | Running yield  | Can't be calculated |
      | Average coupon | 15.4%               |
    When I open the "Running yield" ratio
    Then its page says "Can't be calculated: no value for Kaveri Logistics"
    And its page says "Kaveri Logistics has no value on or before 31/03/2027. Add one from its loan page, then compute ratios again."
    When I open the loans Overview
    Then the loan cards show:
      | Running yield | Can't be calculated |
      | At risk 90+   | 20%                 |

  # E54, and what it is when one does float: SOFR 4.3% + 5.5%
  Scenario: E54 Average spread needs a floating loan
    Given the Alpha Credit Fund loans
    When I compute the fund's ratios for "31/03/2027"
    And I open the "Average spread" ratio
    Then its working is:
      | Principal x spread                 | ₹0.00 |
      | ÷ Principal of floating-rate loans | ₹0.00 |
      | Average spread                     | n/a   |
    And its page says "Principal of floating-rate loans is zero, so there is nothing to measure."
    Given SOFR is 4.3% on "2027-01-01"
    And "Harbor Freight" has the approved loan "Floating note" of 10000000 from "2027-01-01" to "2030-01-01" on SOFR plus 5.5
    And 10000000 was lent on "2027-01-01"
    When I compute the fund's ratios for "31/03/2027"
    Then the loan ratios include:
      | Average spread | 5.5% |

  # Day 90 counts: Orion's payment of 12/09/2026 is 89 days late on 10/12/2026
  Scenario Outline: At risk 90+ days begins on day 90
    Given Orion has its sample loan
    When I compute the fund's ratios for "<date>"
    Then the loan ratios include:
      | At risk 90+ days | <share> |

    Examples:
      | date       | share |
      | 10/12/2026 | 0%    |
      | 11/12/2026 | 100%  |

  # A fund without loans: the ratios it always had, none of the new ones, and no loan table read for them
  Scenario: A fund without loans gets the same ratios as before
    Given Alpha Growth Fund is an equity fund of the same firm, holding 10000000 of "Zephyr Mills"
    When I compute Alpha Growth Fund's ratios for "31/03/2027"
    Then Alpha Growth Fund has these ratios and no others:
      | XIRR                         | 1 |
      | MOIC                         | 3 |
      | RVPI                         | 1 |
      | DPI                          | 1 |
      | TVPI                         | 1 |
      | Portfolio Value to Cost      | 1 |
      | Paid In to Committed Capital | 1 |
      | IRR                          | 2 |
      | Gross Portfolio IRR          | 1 |
    And no loan was read to compute them
    And the page of each of its fund ratios has no loan working

  # X37 on the screens. Meera, first, sees both kinds
  @security
  Scenario: X37 An investor sees the fund's ratios but no loan ratio
    Given the Alpha Credit Fund loans
    And the fund shows its ratios and portfolio to investors
    When I compute the fund's ratios for "31/03/2027"
    Then the Ratios list shows "Running yield" as "17.8%"
    When I am working on loans as Leela
    And I open the fund's Ratios section as an investor
    Then "XIRR" and "TVPI" are listed, and no loan ratio is
    And the ratios' JSON and Excel name "XIRR" and no loan ratio
    When I ask for the address of the "Running yield" ratio, and of its JSON
    Then both are refused, and the "TVPI" ratio still opens

  # X37. A row that would hide a ratio, or show a loan ratio to investors, is refused; the ordinary row is saved
  @import @security
  Scenario: X37 A ratio file can't touch a loan ratio
    Given the Alpha Credit Fund loans
    When I compute the fund's ratios for "31/03/2027"
    Then the Ratios list shows "Recovery rate" as "n/a"
    When I upload these fund ratios:
      | Ratio Name    | Value | Label      | Update Only |
      | Recovery rate | n/a   | Board pack | Yes         |
      | House view    | 1.2   | Loan ratio | No          |
      | Cover         | 1.5   | Board pack | No          |
    Then the upload saved 1 row and refused 2, saying:
      | 'Recovery rate' is a loan ratio. CapHive works it out when you compute ratios, so a file can't change it |
      | The label 'Loan ratio' is kept for ratios CapHive works out from loans                                  |
    And the "Recovery rate" ratio is still "n/a", with no number and hidden from investors
    And the Ratios list shows "Cover" as "1.5 x"

  # X37 in the LP assistant, whose notes could name a borrower
  @security
  Scenario: X37 The LP assistant never reads a loan ratio
    Given the Alpha Credit Fund loans
    And "Kaveri Logistics" has no value
    And I am working on loans as Leela
    And I am working on loans as Meera
    And Leela Family Office has a folio in the fund, called and paid out
    And the fund shows its ratios and portfolio to investors
    When the fund's ratios for "31/03/2027" stop because "No valuation found"
    And the fund also has an ordinary "TVPI" ratio of "1.10x"
    And LP "Leela Family Office" runs the assistant query "SELECT fr.name, fr.display_value, fr.label, fr.notes FROM fund_ratios fr WHERE fr.entity_id IN ({ENTITY_ID}) AND fr.fund_id IN ({FUND_IDS})"
    Then the assistant's answer has "TVPI, 1.10x" and nothing of "Loan ratio, Running yield, Kaveri Logistics"

  # X37 in what is sent to investors. A template that names a loan ratio gets nothing for it
  @security
  Scenario Outline: X37 A loan ratio never reaches <document>
    Given the Alpha Credit Fund loans
    And Leela Family Office has a folio in the fund, called and paid out
    When I compute the fund's ratios for "31/03/2027"
    And <document> is made from a template that asks for MOIC and Running yield
    Then the document has the fund's MOIC and nothing of Running yield

    Examples:
      | document               |
      | a statement of account |
      | a KYC document         |
      | a call letter          |
      | a distribution letter  |
