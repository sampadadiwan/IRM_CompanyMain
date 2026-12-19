# add-jarvis-outbox phase 6 — the panel in a real browser: the batch card, the Approve card, the approval popup and Jarvis being told the
# outcome. Approving is by passkey only: the browser cannot run an authenticator, so the signed response (the webauthn FakeClient) is handed to the
# popup's own controller. The LLM is the scripted fake Gemini. Business rules: H218, H219, H220, E262 (jarvis_outbox.feature has the rest).
@jarvis @ai @outbox @javascript
Feature: Jarvis outbox panel

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera has a passkey "MacBook Touch ID"
    And Meera uses Jarvis at Demo Capital
    And Meera opens the dashboard with Jarvis and starts it

  # H220 — Jarvis is told the outcome (the panel path of H218 and H219 as well; their own scenarios are in jarvis_outbox.feature)
  Scenario: Draft by voice, approve on the card, Jarvis is told
    Given the fake Gemini will draft the reminders for Call 4
    When Meera holds the mic button and lets go
    Then the panel shows the batch card with 7 drafts
    And no outbox email was sent
    Given the fake Gemini will propose sending all but "Bluepeak Capital"
    When Meera holds the mic button and lets go
    Then the panel shows the Approve card for 6 reminders
    When Meera clicks Approve on the panel's card
    Then the approval popup is open with 6 reminders
    Given the fake Gemini will answer the outbox update
    When Meera confirms the popup with her passkey
    Then the drafts of the batch are approved except "Bluepeak Capital"
    And Jarvis is told "Outbox: 6 approved and now being sent"
    And the panel's Approve card shows the outcome
