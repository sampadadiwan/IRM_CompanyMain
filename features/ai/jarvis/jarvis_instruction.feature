# add-jarvis-console (Phase 3) — the instruction Jarvis is given: honest about what it can do, and the rules for the screen tools.
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 3 (E131). Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis instruction

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on

  # E131 — Edge case: Jarvis is told it can only look things up and show them; the screen-tool rules are there; nothing says charts are impossible
  Scenario: Instruction is honest
    When Meera starts Jarvis
    Then the instruction answer includes "You can only look things up and show them"
    And the instruction answer includes "call show_table with pivot"
    And the instruction answer includes "call show_chart"
    And the instruction answer includes "call show_kpis"
    And the instruction answer includes "call the matching resolve tool first"
    And the instruction answer includes "_spoken fields"
    And the instruction answer includes "call explain_last_answer"
    And the instruction answer does not include "cannot chart"
    And the instruction answer does not include "cannot plot"
    And the answer carries the tools "show_table, show_chart, show_kpis"
