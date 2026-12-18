# add-jarvis-voice-spike — turn records and retention (card ⑦). Worked examples: business-rules.md (H6, E10, E11, E12,
# E13, E20). The browser's turn report is posted directly; Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis turn records

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera has started Jarvis
    And Meera's turn 1 had the lookups "fc_1" and "fc_2" totalling 4.2 crore

  # H6 — Happy path: the turn is stored with its texts and timing, linked to the two lookups the server ran
  Scenario: Turn recorded
    When the browser reports turn 1 heard "who is late on fund two's fourth call" and spoken "Seven investors are late, 4.2 crore in total" taking 1900 ms to the first word
    Then Jarvis answers 201
    And Meera's turn 1 is stored with the figure check "ok", first word 1900 ms and 2 lookups
    And the stored turn says heard "who is late on fund two's fourth call"

  # E10 — Edge case: a lookup the browser claims but the server never ran is not linked
  Scenario: Browser reports a lookup that did not happen
    When the browser reports turn 1 heard "who is late" and spoken "4.2 crore" claiming the lookups "fc_1, fc_2, fc_7"
    Then Meera's turn 1 is stored with the figure check "ok", first word nil ms and 2 lookups
    And no lookup "fc_7" exists

  # E11 — Edge case: a spoken figure no lookup carried is flagged for review
  Scenario: Spoken figure differs from looked-up figure
    When the browser reports turn 1 heard "who is late" and spoken "Seven investors owe 5.1 crore" taking 1500 ms to the first word
    Then Meera's turn 1 is stored with the figure check "mismatch", first word 1500 ms and 2 lookups

  # E13 — Edge case: the same report sent twice is stored once
  Scenario: Duplicate turn report
    When the browser reports turn 1 heard "who is late" and spoken "4.2 crore" taking 1900 ms to the first word
    And the browser reports turn 1 heard "who is late" and spoken "4.2 crore" taking 1900 ms to the first word
    Then Jarvis answers 200
    And Meera has 1 turn record

  # E12 — Edge case: records older than the default 90 days go, younger ones stay
  Scenario: 90-day retention
    Given Meera has a turn and a lookup 91 days old and a turn and a lookup 89 days old
    When the Jarvis retention job runs
    Then Meera's old records of 91 days are gone and those of 89 days are kept

  # E20 — Edge case: each firm's own retention period decides
  Scenario: Retention per firm
    Given "Omar Khan" works at "Other Capital" and has an open Jarvis session
    And Demo Capital has its Jarvis retention days set to 30
    And Demo Capital and Other Capital each have a turn 45 days old
    When the Jarvis retention job runs
    Then Demo Capital's 45-day-old turn is gone and Other Capital's is kept
