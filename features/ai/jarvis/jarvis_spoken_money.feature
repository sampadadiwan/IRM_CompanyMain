# add-jarvis-console (Phase 3) — amounts written for speaking in the firm's style, next to the exact figures.
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 3 (H108, E123–E127). Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis spoken money

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the fund "Fund II" with the capital call "Call 4" and 7 investors late

  # H108 — Happy path: no house rules, so the default style; each money value has a spoken sibling and the totals come with words
  Scenario: Rupee amount
    Given Meera has started Jarvis
    When Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """
    Then the row of "Anil Kulkarni" says "due_amount_spoken" as "1.1 crore rupees"
    And the written total of "due_amount" is "₹4,20,00,000.00"
    And the spoken total of "due_amount" is "4.2 crore rupees"

  # E123 — Edge case: "always million and billion" speaks rupees in millions
  Scenario: Firm style million and billion
    Given Demo Capital has the house rules with amount style "international" and decimals 1
    And Meera has started Jarvis
    When Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """
    Then the spoken total of "due_amount" is "42.0 million rupees"

  # E124 — Edge case: dollars are said in millions by default
  Scenario: Dollars by currency
    Given Meera has started Jarvis
    And the KPI tool will answer a dollar amount of "$1,100,000.00"
    When Meera forwards tool call "list_portfolio_kpis" as "fc_d1" for turn 1 with:
      """
      {}
      """
    Then the row of "Acme" says "committed_spoken" as "1.1 million dollars"

  # E125 — Edge case: zero and two decimals
  Scenario Outline: Decimals
    Given Demo Capital has the house rules with amount style "by_currency" and decimals <decimals>
    And Meera has started Jarvis
    When Meera forwards tool call "list_capital_remittances" as "fc_2" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call4}}, "limit": 100}
      """
    Then the spoken total of "due_amount" is "<spoken>"

    Examples:
      | decimals | spoken            |
      | 0        | 4 crore rupees    |
      | 2        | 4.20 crore rupees |

  # E126 — Edge case: lakh and thousand
  Scenario: Small rupee amounts
    Given Meera has started Jarvis
    And the KPI tool will answer rupee amounts of "₹8,50,000.00" and "₹75,000.00"
    When Meera forwards tool call "list_portfolio_kpis" as "fc_s1" for turn 1 with:
      """
      {}
      """
    Then the row of "Small" says "committed_spoken" as "8.5 lakh rupees"
    And the row of "Tiny" says "committed_spoken" as "75 thousand rupees"

  # E127 — Edge case: a large result (CFO review B2) carries each amount as words in place of the raw figure, plus the totals
  Scenario: Large result
    Given Demo Capital's capital call "Call 5" has 62 investors late
    And Meera has started Jarvis
    When Meera forwards tool call "list_capital_remittances" as "fc_5" for turn 1 with:
      """
      {"query": {"capital_call_id_eq": {call5}}, "limit": 100}
      """
    Then the lookup answer for the model has no "due_amount" keys in its rows
    And the answer for the model has no raw money in its rows
    And the spoken total of "due_amount" is "62.0 lakh rupees"
