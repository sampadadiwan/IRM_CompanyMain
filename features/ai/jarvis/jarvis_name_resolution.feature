# add-jarvis-console (Phase 4) — Jarvis finds the investor, fund or company the user means from a name as SPOKEN.
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 4 (H109–H111, E133–E142, X115, X118).
# X116 and X117 are in features/security/jarvis_console_isolation.feature. Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis name resolution

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the investors:
      | Kotak Family Office |
      | Arora Holdings      |
      | Arora Family Trust  |
      | Nair Trust          |
      | Bhavna Shah         |
      | Anil Kulkarni       |
      | Mehta & Sons        |
      | Iyer Ventures       |
    And Demo Capital has the funds "Fund II" and "Fund III"
    And Demo Capital has the portfolio companies "Saffron Foods" and "Nilgiri Health"
    And Meera has started Jarvis

  # H109 — Happy path
  Scenario: Spelling variant
    When Meera asks "resolve_investor" for the name "Bhawna Shah" as "r1"
    Then the name resolves to "one" with the names "Bhavna Shah"
    And the lookup "r1" is of the tool "resolve_investor" with the outcome "ok"
    And the lookup "r1" is recorded as "ok" with 1 rows

  # H110 — Happy path
  Scenario: Number said as a word
    When Meera asks "resolve_fund" for the name "Fund two" as "r1"
    Then the name resolves to "one" with the names "Fund II"

  # H111 — Happy path
  Scenario: Portfolio company
    When Meera asks "resolve_portfolio_company" for the name "Nilgiri" as "r1"
    Then the name resolves to "one" with the names "Nilgiri Health"

  # E133
  Scenario: Two close matches
    When Meera asks "resolve_investor" for the name "Arora" as "r1"
    Then the name resolves to "several" with the names "Arora Family Trust, Arora Holdings"

  # E134
  Scenario: Hindi script
    When Meera asks "resolve_investor" for the name "अनिल कुलकर्णी" as "r1"
    Then the name resolves to "one" with the names "Anil Kulkarni"

  # E135
  Scenario: And for ampersand
    When Meera asks "resolve_investor" for the name "Mehta and Sons" as "r1"
    Then the name resolves to "one" with the names "Mehta & Sons"

  # E136
  Scenario: Title and doubled letter
    When Meera asks "resolve_investor" for the name "Mr Iyyer" as "r1"
    Then the name resolves to "one" with the names "Iyer Ventures"

  # E137 — the nearest is offered (Fund III is Fund II's neighbour here too; the isolation feature covers the case Meera cannot see it)
  Scenario: No match, nearest offered
    When Meera asks "resolve_fund" for the name "Fund Q" as "r1"
    Then the name resolves to "none" with the names ""
    And the nearest names are "Fund II, Fund III"

  # E138
  Scenario: Counts against the session limit
    Given Meera's session started with a lookup limit of 150
    And Meera's session has made 150 lookups
    When Meera asks "resolve_investor" for the name "Nair" as "r1"
    Then the answer for the model says "limit of 150 lookups"

  # E139
  Scenario: Exact name wins
    When Meera asks "resolve_investor" for the name "Arora Holdings" as "r1"
    Then the name resolves to "one" with the names "Arora Holdings"

  # E140
  Scenario: More than five close
    Given Demo Capital has 7 more investors surnamed "Shah"
    When Meera asks "resolve_investor" for the name "Shah" as "r1"
    Then the answer holds 5 matches best first

  # E141 — a very large firm costs no more queries
  Scenario: Very large firm
    Then the same question costs the same number of queries with 20001 investors as with the few

  # E142
  Scenario: Repeated call_ref
    When Meera asks "resolve_investor" for the name "Bhawna Shah" as "r1"
    And Meera asks "resolve_investor" for the name "Bhawna Shah" as "r1"
    Then the tool answered once for "r1" and the session counts 1 lookup

  # X115
  Scenario: Blank name
    When Meera asks "resolve_investor" for the name "" as "r1"
    Then the answer for the model says "name is required"
    And the lookup "r1" is recorded as "error"
    And Meera's session has counted 0 lookups

  # X118
  Scenario: Name too long
    When Meera asks "resolve_investor" for a name of 150 characters as "r1"
    Then the answer for the model says "name is too long (at most 100 characters)"
    And the lookup "r1" is recorded as "error"
    And Meera's session has counted 0 lookups
