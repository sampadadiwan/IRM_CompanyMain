# add-support-assistant — the gate (card ②): who gets the Support Assistant. Every switch is checked on
# the dashboard button, the window, the question and again when the background turn starts.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H1, E1, X1, X3–X7, X10)
@support_assistant
Feature: Support Assistant gate

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H1, E1 — Happy path: every switch on, a company admin with an allowed role sees the button and the why-suggestions
  Scenario: All switches on
    When Meera opens her dashboard
    Then the dashboard offers the Support Assistant
    When Meera opens the Support Assistant
    Then the Support Assistant suggests "Why is this investor's unfunded commitment what it is?"

  # X1, X3, X4 — Error case: any one switch off hides the button
  Scenario Outline: A switch is off
    Given CapHive turns off "<switch>" for Golden Angels
    When Meera opens her dashboard
    Then the dashboard does not offer the Support Assistant
    When Meera opens the Support Assistant's address directly
    Then the Support Assistant window is refused

    Examples:
      | switch                      |
      | Support Assistant           |
      | AI client integration       |
      | the firm's AI client switch |

  # X5 — Error case: Meera's role is not on the firm's allowed list
  Scenario: Role not allowed
    Given Meera's role is not on the firm's allowed list
    When Meera opens her dashboard
    Then the dashboard does not offer the Support Assistant

  # X7 — Error case: CapHive support working in the firm does not get the firm's assistant
  Scenario: CapHive support signed in as the firm
    Given Meera is signed in as CapHive support
    When Meera opens her dashboard
    Then the dashboard does not offer the Support Assistant

  # X10 — Error case: the switch goes off after the question was saved; the turn ends without asking the model
  Scenario: Switched off before the answer runs
    Given Meera's question "Why is my unfunded zero?" is waiting to be answered
    And CapHive turns off "Support Assistant" for Golden Angels
    When the waiting answer runs
    Then the waiting answer reads "This assistant is no longer available."
    And the model was not asked
