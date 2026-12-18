# add-jarvis-console — isolation and refusals gathered from every phase of the console (screens, tools, forms).
# Business rules: openspec/changes/add-jarvis-console/business-rules.md — X107 and X108 (charts, tiles), more rows added by later phases.
# Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis console isolation

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera has started Jarvis

  # X107 — Error case: a chart or a tile on a lookup that never ran draws nothing
  Scenario: Chart or tile on an unknown reference
    When Jarvis draws a "line" chart of "fc_99" with x "as_of" and y "value"
    Then the answer has no screen
    And the answer for the model says "unknown lookup reference"
    When Jarvis shows tiles:
      | label   | call_ref | column | pick  |
      | Revenue | fc_99    | value  | total |
    Then the answer has no screen
    And the answer for the model says "unknown lookup reference"

  # X107 — Error case: another session's lookup is as unknown as one that never ran (the cache key carries the session id)
  Scenario: Another session's lookup
    Given "Arjun Rao" also works at "Demo Capital" and has an open Jarvis session
    And Arjun's session holds the lookup "fc_a1" of "list_portfolio_kpis" with a Revenue row
    When Jarvis draws a "bar" chart of "fc_a1" with x "as_of" and y "value"
    Then the answer has no screen
    And the answer for the model says "unknown lookup reference"
    When Jarvis shows a comparison of "fc_a1" by "portfolio_company" across "as_of" of "value"
    Then the answer has no screen
    And the answer for the model says "unknown lookup reference"

  # X108 — Error case: names with HTML in a chart are literal text in the chart's JSON, never an element
  Scenario: Names with HTML in a chart
    Given Meera's lookup "fc_r1" of "list_capital_remittances" holds:
      | investor      | capital_call | call_amount   |
      | <b>Test</b>   | Call 4       | ₹85,00,000.00 |
    When Jarvis draws a "bar" chart of "fc_r1" with x "investor" and y "call_amount"
    Then the chart labels are "<b>Test</b>"
    And no HTML element named "b" is in the screen

  # X112 — Error case: an employee cannot open or save the house rules, and the menu entry is not offered
  Scenario: Non-admin house rules
    Given Meera is only an employee
    When Meera opens the Jarvis house rules
    Then the Jarvis house rules are refused
    When Meera submits Jarvis house rules by hand
    Then the Jarvis house rules are refused
    And Demo Capital has no house rules saved
    And the Jarvis house rules menu entry is not shown

  # X113 — Error case: another firm's admin cannot write Demo Capital's rules by naming its entity_id; their own firm's record is saved
  Scenario: Forged firm on house rules
    Given "Olga Reddy" is a Jarvis firm admin at "Other Capital" with Jarvis on
    When Olga submits Jarvis house rules for Demo Capital by hand
    Then Other Capital's house rules prefer "From Olga" and Demo Capital has none

  # X114 — Error case: CapHive support using "Login as" cannot open or save a firm's house rules (the admin here is Meera)
  Scenario: Support via Login as on house rules
    Given Meera is signed in through Login as by CapHive support
    When Meera visits the Jarvis house rules without signing in again
    Then the Jarvis house rules are refused
    When Meera submits Jarvis house rules by hand without signing in again
    Then Demo Capital has no house rules saved

  # X116 — Error case: a fund the user may not see is never named, as a match or as the nearest
  Scenario: Fund the user cannot see
    Given Demo Capital has the funds "Fund II" and "Fund III"
    And Meera may only see "Fund II" of Demo Capital's funds
    When Meera asks "resolve_fund" for the name "Fund three" as "r1"
    Then the name resolves to "none" with the names ""
    And the answer names no "Fund III"

  # X117 — Error case: another firm's investor is not found
  Scenario: Another firm's investor
    Given "Other Capital" has the investor "Zephyr Capital"
    When Meera asks "resolve_investor" for the name "Zephyr Capital" as "r1"
    Then the name resolves to "none" with the names ""
    And the answer names no "Zephyr"

  # X119 — Error case: a call in a fund the user may not see is neither counted nor named
  Scenario: Briefing and a fund the user cannot see
    Given the clock reads "18/12/2026 10:00"
    And Demo Capital has the funds "Fund II" and "Fund III"
    And Fund III has a capital call created on "18/12/2026 07:00"
    And Meera may only see "Fund II" of Demo Capital's funds
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing counts 0 for "new capital calls"
    And the answer names no "Hidden Call"

  # X121 — Error case: another firm's records are neither counted nor named
  Scenario: Briefing and another firm
    Given the clock reads "18/12/2026 10:00"
    And Other Capital has a capital call created on "18/12/2026 07:00"
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing counts 0 for "new capital calls"
    And the answer names no "Zephyr Call"

  # X124 — Error case: the browser cannot set the figure notes, a lookup's server time or the session's rules version
  Scenario: Server fields from the browser
    Given Meera's turn 1 had a lookup "fc_1" with the figures "42000000"
    When the browser reports turn 1 with:
      """
      {"heard_text": "x", "spoken_text": "4.2 crore", "figure_notes": [{"phrase": "FORGED", "ok": true}], "server_ms": 999999, "house_rules_version": 9}
      """
    Then Jarvis answers 201
    And Meera's turn 1 kept the server's notes, not "FORGED"

  # X125 — Error case: another user's turn is not found, even by its address
  Scenario: Another user's turn
    Given Meera is only an employee
    And "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"
    And Demo Capital's Jarvis activity this week
    When Meera opens Arjun's turn by its address
    Then the activity screen says it was not found

  # X126 — Error case: an investor persona or an RM is refused
  Scenario Outline: Investor or RM on Jarvis activity
    Given Meera <persona>
    When Meera opens Jarvis activity
    Then the activity screen is refused

    Examples:
      | persona                    |
      | is in the investor persona |
      | holds the RM role          |

  # X127 — Error case: CapHive support using "Login as" is refused
  Scenario: Support using Login as on Jarvis activity
    Given "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"
    When Arjun is signed in through Login as by CapHive support and opens Jarvis activity
    Then the activity screen is refused

  # X128 — Error case: another firm's user cannot open a Demo Capital turn
  Scenario: Another firm's turn
    Given "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"
    And Demo Capital's Jarvis activity this week
    And "Omar Khan" works at "Other Capital" and has an open Jarvis session
    When Omar opens a Demo Capital turn by its address
    Then the activity screen says it was not found

  # X129 — Error case: crafted filters change nothing for a GP user (her own turns only)
  Scenario: Crafted filters
    Given Meera is only an employee
    And "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"
    And Demo Capital's Jarvis activity this week
    When Meera opens Jarvis activity crafted with "user_id=<Arjun>&entity_id=999"
    Then the activity list has 3 rows

  # X130 — Error case: heard text that looks like HTML is shown as text on the list and the turn page
  Scenario: Text with HTML
    Given "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"
    And Meera's turn recorded as heard "<img src=x onerror=alert(1)>"
    When Arjun opens Jarvis activity
    Then the activity screen has no img element or script from the heard text
    When Arjun opens Meera's recorded turn
    Then the turn page has no img element from the heard text
