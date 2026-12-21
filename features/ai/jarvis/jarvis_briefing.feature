# add-jarvis-console (Phase 4) — "what changed since I last looked": counts and the newest names, only what the user may see.
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 5 (H112, E143–E151, X120). X119 and X121 are in
# features/security/jarvis_console_isolation.feature. Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis briefing

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital reports in rupees
    And the clock reads "18/12/2026 10:00"

  # H112 — previous session 30 hours ago
  Scenario: Since the last session
    Given Meera had a Jarvis session at "17/12/2026 04:00"
    And the briefing records of Demo Capital
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing starts "17/12/2026 04:00"
    And the briefing counts 2 for "new capital calls"
    And the briefing names "Call 7, Call 6" for "new capital calls"
    And the briefing counts 3 for "payments received"
    And the briefing total for payments received is "₹3,10,00,000.00"
    And the briefing counts 4 for "KYCs changed"
    And the briefing counts 9 for "documents added"
    And the briefing is cached as 7 rows
    And the lookup "wc1" is of the tool "what_changed" with the outcome "ok"

  # E143
  Scenario: Recent last session
    Given Meera had a Jarvis session at "18/12/2026 08:00"
    And the briefing records of Demo Capital
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing starts "17/12/2026 10:00"
    And the briefing counts 1 for "new capital calls"
    And the briefing names "Call 7" for "new capital calls"

  # E144
  Scenario: Long gap
    Given Meera had a Jarvis session at "28/11/2026 10:00"
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing starts "11/12/2026 10:00"

  # E145
  Scenario: First session ever
    Given Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing starts "17/12/2026 10:00"

  # E146
  Scenario: Named day
    Given the briefing records of Demo Capital
    And Meera starts Jarvis now
    When Meera asks what changed since "2026-12-15"
    Then the briefing starts "15/12/2026 00:00"
    And the briefing counts 4 for "payments received"
    And the briefing total for payments received is "₹3,60,00,000.00"

  # E147
  Scenario: Named day too far back
    Given Meera starts Jarvis now
    When Meera asks what changed since 40 days ago
    Then the briefing starts "17/11/2026 10:00"
    And the briefing says it was limited to "31 days"

  # E148
  Scenario: Nothing new
    Given the briefing records of Demo Capital
    And Demo Capital's records are all older than 20 days
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing words say "Nothing new since 17/12/2026 10:00"

  # E149
  Scenario: More than five documents
    Given Demo Capital has 9 documents added today
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing counts 9 for "documents added"

  # E150
  Scenario: Bounded queries
    Given Demo Capital has 9 documents added today
    And Meera starts Jarvis now
    Then the briefing costs the same number of queries with 90 documents as with 9

  # E151
  Scenario: Payment date boundary
    Given Meera had a Jarvis session at "17/12/2026 04:00"
    And the briefing records of Demo Capital
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing counts 3 for "payments received"

  # E182
  Scenario: Payments in two currencies are never added together
    Given Meera had a Jarvis session at "17/12/2026 04:00"
    And the briefing records of Demo Capital
    And Fund II is in rupees and a dollar fund has a payment of 120000 dated "18/12/2026 09:00"
    And Meera starts Jarvis now
    When Meera asks what changed
    Then the briefing counts 4 for "payments received"
    And the briefing total for payments received says "₹3,10,00,000.00 and $120,000.00" spoken as "3.1 crore rupees and 120 thousand dollars"
    And the payments total costs one query

  # X120
  Scenario Outline: Future or unreadable date
    Given Meera starts Jarvis now
    When Meera asks what changed since "<since>"
    Then the answer for the model says "since must be a past date (YYYY-MM-DD)"
    And the lookup "wc1" is recorded as "error"
    And Meera's session has counted 0 lookups

    Examples:
      | since        |
      | 2026-12-25   |
      | next Tuesday |
