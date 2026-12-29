# The panel in a real browser: the card, the confirmation popup, and Jarvis being told the outcome. The model is the scripted fake Gemini. The
# browser cannot run an authenticator, so the signed answer (the webauthn FakeClient) is handed to the popup's own controller.
# Worked examples H4, H9, E9: docs/modules/ai/jarvis/jarvis_distribution_management_design.md
@jarvis @ai @jarvis_distribution @javascript
Feature: Jarvis distribution panel

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Meera has a passkey "MacBook Touch ID"
    And Meera is an approver
    And "Demo Capital" has the distribution "Distribution 3" of "Demo Fund II" dated 2 days ago, unapproved, with these payments:
      | investor       | gross   | net     | percentage | completed | notice sent |
      | Arora Holdings | 6000000 | 6000000 | 100        | no        | no          |
    And Meera uses Jarvis at Demo Capital
    And Meera opens the dashboard with Jarvis and starts it
    And the fake Gemini will propose approving "Distribution 3"
    When Meera holds the mic button and lets go
    And Meera opens the distribution card on the panel

  # H9 — by voice, then the card, then the passkey; Jarvis is told
  Scenario: Approve from the panel
    When Meera confirms the distribution popup with her passkey
    Then Jarvis is told "Distribution update: Distribution 3 is approved."
    And the panel's distribution card shows "Distribution 3 is approved."
    And "Distribution 3" is approved by Meera

  # E9 — Cancel on the browser's own prompt
  Scenario: A cancelled passkey prompt does nothing
    When the browser cancels the passkey prompt
    And Meera presses the passkey button in the distribution popup
    Then the open distribution popup shows "Cancelled. Nothing was done."
    And "Distribution 3" is not approved
