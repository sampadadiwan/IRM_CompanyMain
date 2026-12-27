@ai
Feature: Are a fund's formulas sound, and do they reach everyone
  As a CFO asking Jarvis or the Support Assistant
  I want to know which rule would stop a run, count something twice or leave somebody out
  So that a wrong rule is found before the figures go out

  # check_fund_formulas. Rules, runs and entries are written straight to their tables: the lookup reads them as text and stored figures, and never
  # runs a rule.

  Background:
    Given there is a user "first_name=Asha" for an entity "entity_type=Investment Fund;name=Rules FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund R" in INR
    And the formula check has "Vridhi LP" in "Fund R" with 40 percent of the fund since "2024-01-10"
    And the formula check has "Bharat LP" in "Fund R" with 60 percent of the fund since "2024-01-10"

  # Main answer: a figure read by name before it is made, one whose rule is off, and a division nothing guards. The rule's text stays out
  Scenario: What is wrong with the rules
    Given the formula check's "Fund R" has these rules:
      | sequence | name       | entry_type | enabled | formula                                                                                                         |
      | 10       | Net Assets | NAV        | yes     | capital_commitment.on_date('Fair Value', 'NAV', @end_date) - capital_commitment.on_date('Tax', 'NAV', @end_date) |
      | 20       | Fair Value | NAV        | yes     | capital_commitment.committed_amount_cents / @units                                                              |
      | 30       | Tax        | NAV        | no      | 5                                                                                                               |
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should include "problems found in the rules"
    And the MCP payload should include "The figure Fair Value is worked out later in the run (Fair Value (number 20))"
    And the MCP payload should include "The figure Tax is made only by a rule that is switched off (Tax (number 30))"
    And the MCP payload should include "1 rule divides by units and does not test for zero"
    And the MCP payload should include "does not prove that the figures are right"
    And the MCP payload should not include "committed_amount_cents"

  # The trap: firms keep one rule for each class or tag under one name. Only two that run together, alike, are a double
  Scenario: Rules that share a name
    Given the formula check's "Fund R" has these rules:
      | sequence | name     | entry_type | enabled | tag_list | formula                                              |
      | 10       | Fee      | Expense    | yes     |          | capital_commitment.unit_type == 'Series A' ? 100 : 0 |
      | 20       | Fee      | Expense    | yes     |          | capital_commitment.unit_type == 'Series B' ? 200 : 0 |
      | 30       | Audit    | Expense    | yes     | Q1       | 100                                                  |
      | 40       | Audit    | Expense    | yes     | Q2       | 100                                                  |
      | 50       | Set Up   | Expense    | yes     |          | 100                                                  |
      | 60       | Set Up   | Expense    | yes     |          | 200                                                  |
      | 70       | Old Fee  | Expense    | yes     |          | 100                                                  |
      | 80       | Old Fee  | Expense    | no      |          | 100                                                  |
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should include "Set Up is made by 2 rules that run together"
    And the MCP payload should include "Audit is made by 2 rules that run together"
    And the MCP payload should include "whether 1 entry name made by several rules with different conditions"
    And the MCP payload should not include "Fee is made by 2 rules"
    # Runs limited to a tag make one or the other
    Given the fees lookup's "Fund R" has a run of "2026-04-01" to "2026-06-30" tagged "Q1"
    And the fees lookup's "Fund R" has a run of "2026-07-01" to "2026-09-30" tagged "Q2"
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should not include "Audit is made by 2 rules"
    And the MCP payload should include "made by several rules that no recent run worked out together"

  # A figure repeated as another type for a report is not a double; an opening balance reads last period's closing, made at the end of the run
  Scenario: Patterns that are right
    Given the formula check's "Fund R" has these rules:
      | sequence | name            | entry_type | enabled | formula                                                                       |
      | 10       | Opening Balance | NAV        | yes     | capital_commitment.get_account_entry('Closing Balance', @start_date - 1.day)  |
      | 20       | Portfolio FMV   | Portfolio  | yes     | 100                                                                           |
      | 30       | Portfolio FMV   | Reporting  | yes     | 100                                                                           |
      | 40       | Closing Balance | NAV        | yes     | capital_commitment.on_date('Opening Balance', 'NAV', @end_date)               |
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should include "not a double: only a total by name alone would count it twice"
    And the MCP payload should include "reads opening figures: Closing Balance"
    And the MCP payload should not include "made by 2 rules"
    And the MCP payload should not include "worked out later in the run"

  Scenario: What one rule holds up, and a rule that is not there
    Given the formula check's "Fund R" has these rules:
      | sequence | name       | entry_type | enabled | formula                                                    |
      | 10       | Fair Value | NAV        | yes     | 100                                                        |
      | 20       | Net Assets | NAV        | yes     | capital_commitment.on_date('Fair Value', 'NAV', @end_date) |
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}, "name": "fair value"}'
    Then the MCP payload should include "\"read_by\":[\"Net Assets\"]"
    And the MCP payload should include "the run would not stop: Net Assets would count it as nil, or use the last period's figure, with no warning"
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}, "name": "Hurdle"}'
    Then the MCP payload should include "has no rule or entry of this name"

  # An investor left out is named; one charged nil was reached; a cost typed as another type reached nobody
  Scenario: Did last quarter's run reach everyone
    Given the formula check's "Fund R" has these rules:
      | sequence | name         | entry_type | enabled | rule_type                      | formula          |
      | 10       | Fund Expense | Expense    | yes     | AllocateAccountEntry-EntryType | fund_unit_setting |
      | 20       | Fee          | Expense    | yes     | GenerateAccountEntry           | 100              |
      | 30       | Carry        | NAV        | yes     | GenerateAccountEntry           | 100              |
    And the formula check's "Fund R" has a finished run from "2026-07-01" to "2026-09-30"
    And the formula check's run of "Fund R" to "2026-09-30" wrote "Fee" of 0 for "Vridhi LP"
    And the formula check's run of "Fund R" to "2026-09-30" wrote "Fee" of 300 for "Bharat LP"
    And the formula check's run of "Fund R" to "2026-09-30" wrote "Carry" of 900 for "Bharat LP"
    And the fees lookup has a bill "Sitting Fees" of 7500 on "2026-09-30" in "Fund R" shared with nobody
    When I call the check_fund_formulas MCP tool with arguments '{"view": "coverage", "fund_id": {{fund:Fund R}}}'
    Then the formula check's rows should read:
      | entry        | investors_reached | missing   | nil_for   | total   |
      | Fund Expense | 0 of 2            | everyone  |           |         |
      | Carry        | 1 of 2            | Vridhi LP |           | ₹900.00 |
      | Fee          | 2 of 2            |           | Vridhi LP | ₹300.00 |
    And the MCP payload should include "Sitting Fees, ₹7,500.00"
    And the MCP payload should include "typed as Non Deal Expense, which no rule shares"
    When I call the why_no_allocation_entry MCP tool with arguments '{"fund_id": {{fund:Fund R}}, "name": "Sitting Fees", "period_end": "2026-09-30"}'
    Then the MCP payload should include "The name is right"

  # A rule that is on and made nothing is told; so is a cost of a type a rule shares, when no investor has a share of it
  Scenario: A rule that made nothing, and a cost typed after the run
    Given the formula check's "Fund R" has these rules:
      | sequence | name             | entry_type | enabled | rule_type                      | formula           |
      | 10       | Non Deal Expense | Expense    | yes     | AllocateAccountEntry-EntryType | fund_unit_setting |
      | 20       | Fee              | Expense    | yes     | GenerateAccountEntry           | 100               |
      | 30       | Carry            | NAV        | yes     | GenerateAccountEntry           | 100               |
    And the formula check's "Fund R" has a finished run from "2026-07-01" to "2026-09-30"
    And the formula check's run of "Fund R" to "2026-09-30" wrote "Fee" of 300 for "Vridhi LP"
    And the formula check's run of "Fund R" to "2026-09-30" wrote "Fee" of 300 for "Bharat LP"
    And the fees lookup has a bill "Sitting Fees" of 7500 on "2026-09-30" in "Fund R" shared with nobody
    When I call the check_fund_formulas MCP tool with arguments '{"view": "coverage", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should include "2 rules that are on made no entry at all"
    And the MCP payload should include "\"entry\":\"Carry\",\"type\":\"NAV\",\"investors_reached\":\"0 of 2\""
    And the MCP payload should include "which a rule shares, and no investor has a share of it: probably typed after the run"
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should include "costs typed after the run"

  Scenario: What changed, and against another fund
    Given the firm has the fund "Fund S" in INR
    And the formula check's "Fund R" has these rules:
      | sequence | name | entry_type | enabled | formula |
      | 10       | Fee  | Expense    | yes     | 100     |
      | 20       | Tax  | Expense    | yes     | 18      |
    And the formula check's "Fund S" has these rules:
      | sequence | name | entry_type | enabled | formula |
      | 10       | Fee  | Expense    | yes     | 250     |
    And the formula check's rule "Fee" of "Fund R" was switched off by the user
    When I call the check_fund_formulas MCP tool with arguments '{"view": "changes", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should include "switched off"
    And the MCP payload should include "Asha"
    When I call the check_fund_formulas MCP tool with arguments '{"view": "changes", "fund_id": {{fund:Fund R}}, "other_fund_id": {{fund:Fund S}}}'
    Then the MCP payload should include "only in Fund R"
    And the MCP payload should include "what it works out"

  # Another firm's fund and one the user may only look at read as missing, and an investor is never offered the lookup
  Scenario: Whose rules are never shown
    Given another firm has the fund "Rival Fund" holding "Rival Co" worth 9999
    And the formula check's "Fund R" has these rules:
      | sequence | name | entry_type | enabled | formula |
      | 10       | Fee  | Expense    | yes     | 100     |
    When I ask the formula check about the other firm's fund
    Then the MCP payload should include "not found"
    And the MCP payload should not include "Rival"
    Given the user can open only the fund "Fund R"
    When I call the check_fund_formulas MCP tool with arguments '{"view": "health", "fund_id": {{fund:Fund R}}}'
    Then the MCP payload should include "not found"
    And the formula check should not be offered to an investor
