# add-jarvis-voice-spike — the scored spike run tooling (card ⑦): the demo firm seed and the score report. No model is called:
# the score is read from stored turn and lookup rows, and the seed only writes ordinary tables.
# Worked examples: business-rules.md (H8, E16, X18).
@jarvis @ai @rack_test
Feature: Jarvis spike seed and score

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on

  # H8 — Happy path: three recorded sessions covering the 30 questions are graded; every question is listed with what was
  # expected and what was looked up, and the totals are set against the targets; a CSV is written to tmp/
  Scenario: Score report
    Given Meera has 3 recorded sessions answering all 30 spike questions
    And question 5 was answered with the wrong lookup
    And question 25's spoken figure did not match
    And question 3 spoke no figure
    When the score is run for those sessions
    Then the score report lists 30 questions
    And the score report line for question 5 says "MISS" and names the expected tool "list_capital_commitments"
    And the score report says "Right lookup and filters .... 29 / 30  (target ≥ 27)"
    And the score report says "Investor names recognised .... 19 / 20  (target ≥ 18)"
    And the score report says "Crore / lakh amounts right .... 10 / 10  (target ≥ 9)"
    And the score report says "Spoken figure = lookup figure .... 28 / 30  (target 30; every miss reviewed)"
    And the score report says "Hindi questions answered .... 5 / 5"
    And the score report says "First word, median / slowest .... 2.0 s / 3.4 s  (target ≤ 3.0 s median)"
    And a score CSV with 30 question rows was written to tmp

  # E16 — Edge case: a question nobody asked is "not asked" and counts as a miss; a turn with no spoken figure is a miss only
  # when the question has a headline figure (question 3 above), not for a list question (question 21 here)
  Scenario: A question not asked
    Given Meera has 3 recorded sessions answering all 30 spike questions
    And question 17 was not asked
    And question 21 spoke no figure
    When the score is run for those sessions
    Then the score report line for question 17 says "not asked"
    And the score report says "Right lookup and filters .... 29 / 30"
    And the score report says "Investor names recognised .... 19 / 20"
    And the score report says "Spoken figure = lookup figure .... 29 / 30"

  # X18 — Error case: the seed stops in production and creates nothing
  Scenario: Seed refused in production
    Given the app thinks it is running in production
    When the demo firm seed is run
    Then the seed stops with "refusing to seed in production"
    And nothing was created: no funds and no investor for Demo Capital

  # The seed also stops on the copy of production data (port 33066), so a made-up firm never lands among real ones
  Scenario: Seed refused on the production-data copy
    Given the database is the production-data copy on port 33066
    When the demo firm seed is run
    Then the seed stops with "refusing to seed the production-data copy"

  # The seed makes the demo firm once: running it twice adds nothing (task 5.1). Fund IX, its overdue Call 1 and that call's
  # remittance come from the briefing top-up (add-jarvis-wow phase 1), hence 3 funds, 3 calls and 29 remittances
  Scenario: Seed twice
    When the demo firm seed is run
    And the demo firm seed is run
    Then the seed printed "Demo Capital ready" twice
    And the first run showed a one-time password and the second did not
    And the demo firm has 3 funds, 29 investors, 3 capital calls and 29 remittances
    And Call 4 has 7 pending remittances adding up to 42000000 rupees
    And the demo firm has the users Meera and Arjun
