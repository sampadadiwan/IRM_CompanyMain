@ai
Feature: A fund's fees, expenses and carry, and whether they agree with what was promised
  As a CFO asking Jarvis or the Support Assistant
  I want fees by investor, set beside the class rate and the side letters
  So that a running total, a bill counted twice or a term nobody has reviewed is never told to me as a fact

  # fund_fees and list_account_entries. The entries are written straight to their table, as an allocation run leaves them: every scenario is about
  # what the lookup says of stored entries, and to whom.

  Background:
    Given there is a user "first_name=Asha" for an entity "entity_type=Investment Fund;name=Fees FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund F" in INR
    And the fees lookup's "Fund F" charges class "Series A" 2 percent a year on the commitment, a quarter at a time
    And the fees lookup has "Vridhi LP" in "Fund F" with 50000000 committed on "2024-01-10"
    And the fees lookup has "Bharat LP" in "Fund F" with 60000000 committed on "2024-01-10"
    And the fees lookup has charged "Vridhi LP" of "Fund F" a fee of 250000 and tax of 45000 for the quarter to "2026-09-30"
    And the fees lookup has charged "Bharat LP" of "Fund F" a fee of 300000 and tax of 54000 for the quarter to "2026-09-30"

  # Main answer, and the trap: the running total and the fund's own total of the same fee are not added in
  Scenario: Who paid what last quarter
    Given the fees lookup's "Fund F" keeps running totals of 9900000 beside its fees on "2026-09-30"
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": {{fund:Fund F}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the fees lookup should list these rows:
      | investor  | fee_charged | tax_on_fee | fee_with_tax |
      | Bharat LP | ₹300,000.00 | ₹54,000.00 | ₹354,000.00  |
      | Vridhi LP | ₹250,000.00 | ₹45,000.00 | ₹295,000.00  |
      | Total     | ₹550,000.00 | ₹99,000.00 | ₹649,000.00  |

  # One fee under six names: the plain one is counted, and the fund's own figure for the quarter agrees with it
  Scenario: A fund that keeps working figures and copies beside its fee
    Given the fees lookup's "Fund H" is a new fund of "Harsha LP" with these entries:
      | name                             | type    | rule_for   | days       | amount |
      | Management Fees                  | Expense | accounting | 2026-09-30 | 34100  |
      | Management fee for quarter       | Expense | accounting | 2026-09-30 | 14900  |
      | Total applicable management fees | Expense | accounting | 2026-09-30 | 400000 |
      | Quarterly Management Fees        | Expense | reporting  | 2026-09-30 | 34100  |
      | YTD Management Fees              | Expense | reporting  | 2026-09-30 | 68200  |
      | Since Inception Management Fees  | Expense | reporting  | 2026-09-30 | 400000 |
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": {{fund:Fund H}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the fees lookup should list these rows:
      | investor  | fee_charged |
      | Harsha LP | ₹34,100.00  |
      | Total     | ₹34,100.00  |
    And the MCP payload should include "the same as what was counted"
    And the MCP payload should include "Not counted, as they may be the same money again"
    And the MCP payload should not include "49,000"

  # The fee has a day of its own in the quarter; its copy and the steps of the sharing out are made again at every run date
  Scenario: A fund whose steps are stored again at every run date
    Given the fees lookup's "Fund H" is a new fund of "Harsha LP" with these entries:
      | name                                            | type                 | rule_for   | days                               | amount |
      | Management Fees                                 | Non Deal Expense     | accounting | 2026-08-12                         | 4900   |
      | Quarterly Management Fees                       | Non Deal Expense     | reporting  | 2026-07-31, 2026-08-31, 2026-09-30 | 4900   |
      | Apportioned Expenses Management Fees            | Apportioned Expenses | accounting | 2026-07-31, 2026-08-31, 2026-09-30 | 4900   |
      | Unapportioned Non Deal Expenses Management Fees | Unapportioned        | accounting | 2026-07-31, 2026-08-31, 2026-09-30 | 30000  |
      | Reinvestments: Investment Management Fee        | Reinvestments        | accounting | 2026-09-30                         | 1200   |
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": {{fund:Fund H}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the fees lookup should list these rows:
      | investor  | fee_charged |
      | Harsha LP | ₹4,900.00   |
      | Total     | ₹4,900.00   |
    And the MCP payload should include "the same as what was counted"

  # No plain name: the names are given, and nothing is added or chosen
  Scenario: Which name is the fee is not known
    Given the fees lookup's "Fund H" is a new fund of "Harsha LP" with these entries:
      | name                                     | type                 | rule_for   | days                   | amount |
      | Apportioned Expenses Management Fees     | Apportioned Expenses | accounting | 2026-08-31, 2026-09-30 | 4900   |
      | Reinvestments: Investment Management Fee | Reinvestments        | accounting | 2026-09-30             | 1200   |
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": {{fund:Fund H}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the MCP payload should include "No entry is plainly the management fee"
    And the MCP payload should include "\"amount_recorded\":\"₹4,900.00\""
    And the MCP payload should not include "fee_charged"

  # The class rate agrees, and that is not the whole answer: a side letter says less, and nobody has reviewed it
  Scenario: Are we charging the reduced fee
    Given the fees lookup has a side letter for "Vridhi LP" of "Fund F" saying "Management fee reduced to 1.75% from the third year"
    When I call the fund_fees MCP tool with arguments '{"view": "check", "fund_id": {{fund:Fund F}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the MCP payload should include "charged at the class rate of 2%, not 1.75%"
    And the MCP payload should include "waiting for review, not in force yet"
    And the MCP payload should include "\"about_difference\":\"₹31,250.00\""
    And the MCP payload should include "\"counted_from\":\"2026-01-10\""
    And the MCP payload should include "agrees: every fee is the class rate"

  # An investor already on the lower rate was charged that, not nothing
  Scenario: The reduced fee is already charged
    Given the fees lookup has a side letter for "Vridhi LP" of "Fund F" saying "Management fee reduced to 1.75% from the third year"
    And the fees lookup has charged "Vridhi LP" of "Fund F" a fee of 218750 and tax of 39375 for the quarter to "2026-06-30"
    When I call the fund_fees MCP tool with arguments '{"view": "check", "fund_id": {{fund:Fund F}}, "investor_name": "Vridhi", "from_date": "2026-04-01", "to_date": "2026-06-30"}'
    Then the MCP payload should include "nothing was charged above the letter's rate"
    And the MCP payload should include "\"charged\":\"₹218,750.00\""

  # A shorter run is left out only when a longer one of the same kind made its entries again
  Scenario: Another kind of run over the same dates hides no fee
    Given the fees lookup's "Fund F" has the fees to "2026-09-30" from a run of "2026-07-01" to "2026-09-30" tagged ""
    And the fees lookup's "Fund F" has a run of "2026-07-01" to "2026-12-31" tagged "Reports"
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": {{fund:Fund F}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the MCP payload should include "₹550,000.00"
    Given the fees lookup's "Fund F" has a run of "2026-07-01" to "2026-12-31" tagged ""
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": {{fund:Fund F}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the MCP payload should include "is left out: the whole period's run has it"
    And the MCP payload should not include "₹550,000.00"

  # A bill and the investors' shares of it are one amount; a bill of another type was missed
  Scenario: What the fund spent, and what was not shared
    Given the fees lookup has a bill "Legal Fees" of 100000 on "2026-09-20" in "Fund F" shared with "Bharat LP"
    And the fees lookup has a bill "Sitting Fees" of 7500 on "2026-09-30" in "Fund F" shared with nobody
    When I call the fund_fees MCP tool with arguments '{"view": "expenses", "fund_id": {{fund:Fund F}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the fees lookup should list these rows:
      | expense                     | fund_bill   | shared_with_investors | not_shared |
      | Legal Fees                  | ₹100,000.00 | ₹100,000.00           |            |
      | Sitting Fees                | ₹7,500.00   | ₹0.00                 | ₹7,500.00  |
      | Total                       | ₹107,500.00 | ₹100,000.00           | ₹7,500.00  |
      | Management fee with its tax |             |                       |            |
    When I call the list_account_entries MCP tool with arguments '{"fund_ids": [{{fund:Fund F}}], "aggregate": "sum", "query": {"name_eq": "Legal Fees"}}'
    Then the MCP payload should include "the same money is in it more than once"

  # Carry is a balance on a day, an estimate, and before it is taken the returns are higher
  Scenario: How much carry has built up
    Given the fees lookup has carry of 800000 on "2026-06-30" and 900000 on "2026-09-30" for "Bharat LP" of "Fund F"
    When I call the fund_fees MCP tool with arguments '{"view": "carry", "fund_id": {{fund:Fund F}}, "split_by": "fund"}'
    Then the MCP payload should include "\"carry_built_up\":\"₹900,000.00\""
    And the MCP payload should include "no carry is recorded as paid"
    And the MCP payload should include "before carry"
    And the MCP payload should not include "1,700,000"

  # The steps of a waterfall: none is picked as the carry, and none are added
  Scenario: Which name is the carry is not known
    Given the fees lookup's "Fund H" is a new fund of "Harsha LP" with these entries:
      | name                      | type  | rule_for   | days       | amount |
      | Realized Carry LP Share   | Carry | accounting | 2026-09-30 | 1000   |
      | Unrealized Carry GP Share | Carry | accounting | 2026-09-30 | 2000   |
      | Total Carry uploaded      | Carry | accounting | 2026-09-30 | 3000   |
    When I call the fund_fees MCP tool with arguments '{"view": "carry", "fund_id": {{fund:Fund H}}}'
    Then the MCP payload should include "which is the manager's carry is not known"
    And the MCP payload should not include "carry_built_up"
    And the MCP payload should not include "6,000"

  # Carry asked for as if it were a fee: two quarters of a balance are never added
  Scenario: Carry is not a charge
    Given the fees lookup has carry of 800000 on "2026-06-30" and 900000 on "2026-09-30" for "Bharat LP" of "Fund F"
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "fund_id": {{fund:Fund F}}, "name": "carry"}'
    Then the MCP payload should include "use view carry"
    And the MCP payload should not include "1,700,000"

  # A quarter nobody has run is not a fee of zero
  Scenario: A period with nothing charged
    When I call the fund_fees MCP tool with arguments '{"view": "charged", "from_date": "2026-10-01", "to_date": "2026-12-31"}'
    Then the MCP payload should include "nothing has been charged after that"
    And the MCP payload should not include "550,000"

  # Another firm's fund reads as missing, and investors and their advisors are never offered the lookup
  Scenario: Whose fees are never shown
    Given another firm has the fund "Rival Fund" holding "Rival Co" worth 9999
    When I ask the fees lookup about the other firm's fund
    Then the MCP payload should include "That fund was not found"
    And the MCP payload should not include "Rival"
    And the fees lookup should not be offered to an investor
