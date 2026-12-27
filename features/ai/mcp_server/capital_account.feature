@ai @capital_account
Feature: A capital account from its opening to its closing balance, and the runs behind it
  As a fund accountant asking Jarvis or the Support Assistant
  I want the quarter, the year to date and since inception beside each other, and to know which were stored
  So that I never quote three periods added together, or a balance added up over its quarters

  Background:
    Given there is a user "first_name=Meera" for an entity "entity_type=Investment Fund;name=Acme FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund C" in INR
    And the fees lookup has "Bharat LP" in "Fund C" with 1000000 committed on "2026-01-10"
    And the capital account of "Bharat LP" in "Fund C" has two quarters run to "2026-09-30"

  # Nothing is stored for the three periods: each line is worked out, says so, and the lines make up the closing balance
  Scenario: From the opening balance to the closing one
    When I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": {{fund:Fund C}}, "investor_name": "Bharat", "as_of": "2026-09-30"}'
    Then the capital account should have the lines:
      | line                       | quarter     | since_inception | source                                          |
      | Opening balance of capital | ₹576,400.00 | ₹0.00           | the closing balance of the period before        |
      | Capital called             | ₹0.00       | ₹600,000.00     | worked out from calls and payments, not stored  |
      | Change in unrealised gain  | ₹80,000.00  | ₹80,000.00      | worked out, not stored                          |
      | Income                     | ₹3,600.00   | ₹3,600.00       | worked out, not stored                          |
      | Management fee             | ₹20,000.00  | ₹40,000.00      | worked out, not stored                          |
      | Tax on the fee (GST or VAT) | ₹3,600.00  | ₹7,200.00       | worked out, not stored                          |
      | Closing balance of capital | ₹636,400.00 | ₹636,400.00     | stored                                          |
    And the MCP payload should not include "Not explained by the lines above"

  # The owner's rule: committed less called, 4 lakh. Less paid it would be 6 lakh
  Scenario: Unfunded is committed less called
    When I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": {{fund:Fund C}}, "investor_name": "Bharat", "as_of": "2026-09-30"}'
    Then the capital account should have the lines:
      | line                | on_date     |
      | Unfunded commitment | ₹400,000.00 |

  # What the firm stores is read as it is: 20,000, 40,000 and 90,000 are never 1,50,000
  Scenario: The firm stores the three periods itself
    Given the capital account of "Bharat LP" in "Fund C" stores "Management Fees" as 20000, 40000 and 90000 on "2026-09-30"
    When I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": {{fund:Fund C}}, "investor_name": "Bharat", "as_of": "2026-09-30"}'
    Then the capital account should have the lines:
      | line            | quarter    | year_to_date | since_inception | source |
      | Management Fees | ₹20,000.00 | ₹40,000.00   | ₹90,000.00      | stored |
    And the MCP payload should not include "₹150,000.00"
    And the MCP payload should include "Not checked for since inception"

  # A total and its parts are stored side by side: each cost is shown, the total is not counted twice, and the lines reach the closing balance
  Scenario: The firm's own lines are checked against the closing balance
    Given the capital account of "Bharat LP" in "Fund C" stores "Management Fees" as 20600, 41200 and 41200 on "2026-09-30"
    And the capital account of "Bharat LP" in "Fund C" stores "Setup Fees" as 2000, 4000 and 4000 on "2026-09-30"
    And the capital account of "Bharat LP" in "Fund C" stores "Stamp Duty" as 1000, 2000 and 2000 on "2026-09-30"
    And the capital account of "Bharat LP" in "Fund C" stores "Opex and stamp" as 3000, 6000 and 6000 on "2026-09-30"
    When I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": {{fund:Fund C}}, "investor_name": "Bharat", "as_of": "2026-09-30"}'
    Then the capital account should have the lines:
      | line       | quarter   | source |
      | Setup Fees | ₹2,000.00 | stored |
      | Stamp Duty | ₹1,000.00 | stored |
    And the MCP payload should include "make up the closing balance for the quarter, the year to date, and since inception"
    And the MCP payload should include "Opex and stamp is not counted: it is Setup Fees and Stamp Duty together"

  # An old name that stopped, and a percentage: neither is the balance
  Scenario: Which name is the closing balance
    Given the capital account of "Bharat LP" in "Fund C" also keeps "Capital Closing" at 111 on "2026-03-31"
    And the capital account of "Bharat LP" in "Fund C" also keeps "Capital Closing %" at 50 on "2026-09-30"
    When I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": {{fund:Fund C}}, "investor_name": "Bharat", "as_of": "2026-09-30"}'
    Then the capital account should have the lines:
      | line                       | quarter     | made_of         |
      | Closing balance of capital | ₹636,400.00 | Closing Capital |

  # The call was made in May, and this investor joined in August: it is money of this quarter, not a gain
  Scenario: An investor of a later close catches up on an earlier call
    Given the fees lookup has "Late LP" in "Fund C" with 500000 committed on "2026-08-01"
    And the capital account of "Late LP" in "Fund C" is called 300000 on the first call and closes at 280000 on "2026-09-30"
    When I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": {{fund:Fund C}}, "split_by": "investor", "as_of": "2026-09-30"}'
    Then the positions lookup's row for "Late LP" should have:
      | opening_balance | ₹0.00       |
      | capital_called  | ₹300,000.00 |
      | profit_or_loss  | -₹20,000.00 |

  Scenario: Whose balance fell
    Given the fees lookup has "Priya LP" in "Fund C" with 500000 committed on "2026-01-10"
    And the capital account of "Priya LP" in "Fund C" closed at 300000 on "2026-06-30" and 250000 on "2026-09-30"
    When I call the investor_positions MCP tool with arguments '{"view": "capital_account", "fund_id": {{fund:Fund C}}, "split_by": "investor", "as_of": "2026-09-30"}'
    Then the positions lookup should list exactly "Priya LP, Bharat LP"
    And the MCP payload should include "\"balance_change\":\"-₹50,000.00\""
    And the MCP payload should include "1 of 2 folios fell in the quarter"

  # Making the statements stores a run too, and changes no figure
  Scenario: Was the quarter run twice
    Given the fees lookup's "Fund C" has a run of "2026-09-30" to "2026-09-30" tagged "Financial Statements"
    When I call the list_allocation_runs MCP tool with arguments '{"fund_ids": [{{fund:Fund C}}]}'
    Then the MCP payload should include "it changed no figure of the accounts"
    And the MCP payload should include "\"finished_runs_like_this\":1"
    And the MCP payload should include "\"run_by\":\"Meera"

  Scenario: A figure the fund does not record
    When I call the trace_allocation_figure MCP tool with arguments '{"fund_id": {{fund:Fund C}}, "name": "Stamp Duty"}'
    Then the MCP payload should include "the fund records no such figure"

  # Another firm's fund reads as missing, and investors are never offered the lookup
  Scenario: Whose capital account is never shown
    Given another firm has the fund "Rival Fund" holding "Rival Co" worth 9999
    When I ask for the capital account of the other firm's fund
    Then the MCP payload should include "That fund was not found"
    And the MCP payload should not include "Rival"
    And the capital account should not be open to an investor
