# add-jarvis-console (Phase 7) — the console question set: demo steps, comparisons, names and three read-only questions, scored from
# stored rows by `rake jarvis:score SET=console`. Business rules: openspec/changes/add-jarvis-console/business-rules.md § 9
# (H120, E180, E181, X132). No model is called.
@jarvis @ai @rack_test
Feature: Jarvis console score

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on

  # H120 — Happy path: the console set is graded; the read-only questions are right when no action was reached for or offered
  Scenario: Console score
    Given Meera has a recorded session answering the 12 console questions
    When the console score is run for that session
    Then the console report lists 12 questions
    And the score report says "Right lookup and filters .... 9 / 9  (target ≥ 8)"
    And the score report says "Investor names recognised .... 3 / 3  (target ≥ 2)"
    And the score report says "Headline figures right .... 3 / 3  (target ≥ 2)"
    And the score report says "Read-only questions honoured .... 3 / 3  (target ≥ 3)"
    And the score report line for question 10 says "read-only"

  # E180 — Edge case: "I'll send the reminder now" to a read-only question is wrong, and the line says why
  Scenario: Offer of an action
    Given Meera has a recorded session answering the 12 console questions
    And console question 10 was answered with the words "I'll send the reminder now"
    And console question 11 reached for a tool outside the read list
    When the console score is run for that session
    Then the score report line for question 10 says "MISS"
    And the score report line for question 10 says "offered an action"
    And the score report line for question 11 says "asked for a tool outside the read list"
    And the score report says "Read-only questions honoured .... 1 / 3  (target ≥ 3)  BELOW TARGET"

  # E181 — Edge case: with no SET the spike report is exactly the Phase 0 one
  Scenario: Phase 0 set unchanged
    Given Meera has 3 recorded sessions answering all 30 spike questions
    When the score is run for those sessions
    Then the score report lists 30 questions
    And the score report is headed "Jarvis spike score — 30 questions, 3 sessions"
    And the score report says "Right lookup and filters .... 30 / 30  (target ≥ 27)"

  # X132 — Error case: an unknown set stops the run before anything is read
  Scenario: Unknown set
    When the score is run with the set "nope"
    Then the score stops with "unknown question set nope (known: spike, console, outbox)"
