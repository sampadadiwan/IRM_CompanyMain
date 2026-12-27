@ai
Feature: A fund's ledger and its financial statements, as stored
  As a CFO asking Jarvis or the Support Assistant
  I want the bank by the books, the journals that wait and the figures of a statement
  So that a draft is never told to me as final, and an entry nobody placed is named

  # fund_ledger, list_ledger_journals and get_statement_checks. The statements' figures are written straight to their tables, as a generation leaves
  # them: every scenario is about what the lookup says of stored figures, and to whom.

  Background:
    Given there is a user "first_name=Asha;last_name=Rao" for an entity "entity_type=Investment Fund;name=Ledger FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund L" in INR
    And the ledger lookup's "Fund L" keeps a ledger from "2026-04-01"
    And the ledger lookup's "Fund L" has the "approved" journal "Opening balance" on "2026-03-31" of "Bank:1000000, Unit capital contributed:1000000"
    And the ledger lookup's "Fund L" has the "approved" journal "Audit fee paid" on "2026-07-10" of "Bank:-40000, Professional fees:40000"
    And the ledger lookup's "Fund L" has statements to "2026-06-30" that are locked with "Bank:1000000:1000000, Unit capital contributed:1000000:1000000"
    And the ledger lookup's "Fund L" has statements to "2026-09-30" that are a draft with "Bank:960000:1000000, Unit capital contributed:1000000:1000000, Professional fees:40000:0"

  # Main answer: a draft beside the locked quarter, every change worked out, and it says which is which
  Scenario: The balance sheet, and what changed since June
    When I call the fund_ledger MCP tool with arguments '{"view": "statement", "fund_id": {{fund:Fund L}}}'
    Then the MCP payload should include "\"state\":\"draft\""
    And the MCP payload should include "on 30/06/2026 (locked)"
    And the ledger lookup's line "Bank" should read:
      | at_end      | at_start      | change_in_period |
      | ₹960,000.00 | ₹1,000,000.00 | ₹-40,000.00      |
    When I call the fund_ledger MCP tool with arguments '{"view": "statement", "fund_id": {{fund:Fund L}}, "statement": "cash_flow"}'
    Then the MCP payload should include "has no cash flow statement"

  # The trap: what stops the lock is the entry on no line. The bank difference is a warning, and its paise are not cut off
  Scenario: Why the quarter cannot be locked
    Given the ledger lookup's "Fund L" has an entry "Sitting Fees" of 7500 on "2026-09-30" that is on no line
    And the ledger lookup's "Fund L" has a bank statement difference of "1249999.9996" cents to "2026-09-30"
    When I call the fund_ledger MCP tool with arguments '{"view": "status", "fund_id": {{fund:Fund L}}}'
    Then the MCP payload should include "Map or exclude 1 entry before locking"
    And the MCP payload should include "\"entry\":\"Sitting Fees\""
    And the MCP payload should include "₹12,500.00 above the bank statement"
    When I ask for the statement checks of "Fund L" to "2026-09-30"
    Then the MCP payload should include "\"name\":\"Sitting Fees\""
    And the MCP payload should include "\"diff\":\"₹12,500.00\""

  # What waits is in no figure, and is said beside them
  Scenario: What moved through the bank
    Given the ledger lookup's "Fund L" has the "submitted" journal "Valuer paid" on "2026-08-10" of "Bank:-5000, Professional fees:5000"
    When I call the fund_ledger MCP tool with arguments '{"view": "movements", "fund_id": {{fund:Fund L}}, "from_date": "2026-07-01", "to_date": "2026-09-30"}'
    Then the MCP payload should include "\"closing\":\"₹960,000.00\""
    And the MCP payload should include "not the bank's own figure"
    And the MCP payload should include "\"what\":\"Valuer paid\""

  # An old draft was left out of a list of drafts, because only 90 days were read
  Scenario: A journal sent back long ago
    Given the ledger lookup's "Fund L" has the "draft" journal "Courier charges" on "2025-05-10" of "Bank:-450, Professional fees:450"
    And the ledger lookup's journal "Courier charges" was sent back because "Paid by the manager"
    When I call the list_ledger_journals MCP tool with arguments '{"fund_id": {{fund:Fund L}}, "status": "draft"}'
    Then the MCP payload should include "Courier charges"
    And the MCP payload should include "\"dates_covered\":\"any date\""
    When I call the fund_ledger MCP tool with arguments '{"view": "journals", "fund_id": {{fund:Fund L}}, "status": "draft"}'
    Then the MCP payload should include "\"sent_back_because\":\"Paid by the manager\""
    And the MCP payload should not include "Audit fee paid"

  # The ledger counts a call from its due date, approved or not. Nobody owes on one that nobody approved
  Scenario: A call nobody approved is not owed
    Given the fees lookup has "Vridhi LP" in "Fund L" with 5000000 committed on "2026-04-10"
    And the ledger lookup has "Vridhi LP" of "Fund L" called for 80000 on "Call 1", approved
    And the ledger lookup has "Vridhi LP" of "Fund L" called for 300000 on "Call 2", not approved
    When I call the fund_ledger MCP tool with arguments '{"view": "movements", "fund_id": {{fund:Fund L}}, "account": "investors_owe"}'
    Then the MCP payload should include "\"closing\":\"₹380,000.00\""
    And the MCP payload should include "\"short_on_calls_due\":\"₹80,000.00\""
    And the MCP payload should include "\"by_investor\":[{\"investor\":\"Vridhi LP\",\"capital_call\":\"Call 1\",\"still_owed\":\"₹80,000.00\"}]"
    And the MCP payload should include "\"in_the_ledger_call_not_approved\":[{\"capital_call\":\"Call 2\""

  # 50 are shown and one more is read: a cut list said that 51 matched
  Scenario: A long list of journals says how many there are
    Given the ledger lookup's "Fund L" has 60 more approved journals on "2026-08-20"
    When I call the fund_ledger MCP tool with arguments '{"view": "journals", "fund_id": {{fund:Fund L}}}'
    Then the MCP payload should include "\"limited\":true,\"matching\":62"

  # Another firm's fund reads as missing, and investors and relationship managers are never offered the lookup
  Scenario: Whose books are never shown
    Given another firm has the fund "Rival Fund" holding "Rival Co" worth 9999
    When I ask the ledger lookup about the other firm's fund
    Then the MCP payload should include "That fund was not found"
    And the MCP payload should not include "Rival"
    And the ledger lookup should not be offered to an investor or a relationship manager
