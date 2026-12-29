# add-jarvis-voice-spike — isolation and refusals, first part (phase 1: gate, sessions, allowances). Lookup scenarios
# (X9–X15) are added with phase 2. Worked examples: business-rules.md (X4, X6, X7, X20, X21).
@jarvis @ai @rack_test
Feature: Jarvis isolation

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on

  # X4 — Error case: CapHive support using "Login as" never gets Jarvis of the user they act as
  Scenario: Support using Login as
    Given Meera is signed in through Login as by CapHive support
    Then Jarvis is not offered to Meera
    When Meera starts Jarvis
    Then Jarvis answers 403 "Jarvis is not available for your account."
    And no Jarvis session exists

  # X6 — Error case: an investor persona or an RM is refused
  Scenario Outline: Investor or RM persona
    Given Meera <persona>
    Then Jarvis is not offered to Meera
    When Meera starts Jarvis
    Then Jarvis answers 403 "Jarvis is not available for your account."

    Examples:
      | persona                |
      | is in the investor persona |
      | holds the RM role |

  # X7 — Error case: another user's session can be neither reconnected nor ended
  Scenario: Another user's session
    Given "Arjun Rao" also works at "Demo Capital" and has an open Jarvis session
    When Meera reconnects Arjun's session
    Then Jarvis answers 404
    When Meera ends Arjun's session
    Then Jarvis answers 404
    And Arjun's session is still open
    When Meera forwards a lookup to Arjun's session
    Then Jarvis answers 404
    And no lookup rows exist

  # Also X7 (error): a firm's session is invisible to another firm's user too
  Scenario: Another firm's session
    Given "Omar Khan" works at "Other Capital" and has an open Jarvis session
    When Meera reconnects Omar's session
    Then Jarvis answers 404

  # X20 — Error case: a firm admin cannot set allowances, not even with a hand-added field
  Scenario: Firm admin cannot change allowances
    When Meera opens her firm's Entity Settings
    Then no Jarvis allowance field is shown
    When Meera submits her firm's settings with Jarvis lookups per session 999 added
    Then Demo Capital's Jarvis lookups per session is blank

  # X21 — Error case: CapHive support (not super) cannot change allowances
  Scenario: CapHive support cannot change allowances
    Given Sam is a CapHive support user
    When Sam saves Jarvis sessions per day 500 for "Demo Capital" in the admin entity form
    Then the change is refused with "Only super admins can change Jarvis limits."
    And Demo Capital's Jarvis sessions per day is blank

  # Also X21 (edge): support can still save the other settings when the Jarvis values are untouched
  Scenario: CapHive support saves other settings
    Given Sam is a CapHive support user
    When Sam saves the admin entity form for "Demo Capital" without touching Jarvis
    Then the admin entity form is saved

  # X9 — Error case: a fund of another firm reads as not found, with no figures
  Scenario: Record the user may not see
    Given "Omar Khan" works at "Other Capital" and has an open Jarvis session
    And "Other Capital" has the fund "Fund III"
    And Meera has started Jarvis
    When Meera forwards tool call "get_fund_details" as "fc_40" for turn 1 with:
      """
      {"fund_id": {fund3}}
      """
    Then Jarvis answers 200
    And the answer for the model says "not found or access denied"
    And the lookup "fc_40" is recorded as "error"
    And no lookup was kept for the table

  # X10 — Error case: another firm's user posting to Meera's session finds nothing
  Scenario: Another firm's user posts a lookup
    Given "Omar Khan" works at "Other Capital" and has an open Jarvis session
    And Meera has started Jarvis
    When Omar forwards a lookup to Meera's session
    Then Jarvis answers 404
    And no lookup rows exist

  # X15 — Error case: ownership fields and a foreign page reference sent by the browser are ignored
  Scenario: Forged extras ignored
    Given "Omar Khan" works at "Other Capital" and has an open Jarvis session
    And Meera has started Jarvis
    When Meera forwards tool call "list_funds" as "fc_41" for turn 1 with extra fields:
      | entity_id | 999999 |
      | user_id   | 999999 |
    Then Jarvis answers 200
    And the lookups of Meera's session belong to Meera and Demo Capital
    When Meera starts Jarvis with the page "https://evil.example/x"
    Then Jarvis answers 201
    And the instruction does not mention "evil"
