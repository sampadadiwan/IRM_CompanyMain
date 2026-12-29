# add-jarvis-voice-spike — the gate (card ②): who is offered Jarvis. Every switch is checked on the offer and on each
# request. Worked examples: openspec/changes/add-jarvis-voice-spike/business-rules.md (H1, E17, X1, X2, X3, X5).
# The dashboard panel itself arrives in phase 4 (jarvis_panel.feature); here "offered" is the policy the panel asks.
@jarvis @ai @rack_test
Feature: Jarvis gate

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on

  # H1 — Happy path: every switch on, a company admin with an allowed role and a Gemini key is offered Jarvis
  Scenario: All switches on
    Then Jarvis is offered to Meera
    When Meera starts Jarvis
    Then Jarvis answers 201

  # E17 — Edge case: CapHive switching Jarvis on writes a security event and tells the firm's admins
  Scenario: Switching Jarvis on is a security event
    Given Jarvis is off for "Demo Capital"
    And Ravi is a CapHive super admin
    When Ravi ticks Jarvis for "Demo Capital" in the admin entity form
    Then Jarvis is on for "Demo Capital"
    And a "jarvis_enabled" security event is recorded for "Demo Capital"

  # X1 — Error case: CapHive's switch for the firm is off
  Scenario: Firm switch off
    Given Jarvis is off for "Demo Capital"
    Then Jarvis is not offered to Meera
    When Meera starts Jarvis
    Then Jarvis answers 403 "Jarvis is not available for your firm."

  # X2 — Error case: AI client integration is off for the firm (either switch)
  Scenario Outline: AI client integration refused
    Given CapHive turns off "<switch>" for "Demo Capital"
    Then Jarvis is not offered to Meera
    When Meera starts Jarvis
    Then Jarvis answers 403 "<message>"

    Examples:
      | switch                      | message                                                    |
      | AI client integration       | MCP is not available for this organization                 |
      | the firm's AI client switch | MCP is not enabled for this organization                   |

  # X3 — Error case: Meera's role is not on the firm's allowed list
  Scenario: Role not allowed
    Given Meera's role is not on the firm's allowed list
    Then Jarvis is not offered to Meera
    When Meera starts Jarvis
    Then Jarvis answers 403 "Your role does not have MCP access"

  # X5 — Error case: the firm has no Gemini key
  Scenario: No Gemini key
    Given "Demo Capital" has no Gemini key
    When Meera starts Jarvis
    Then Jarvis answers 422 "Add your firm's Gemini key in Entity Settings to use Jarvis."
    And no Jarvis session exists
