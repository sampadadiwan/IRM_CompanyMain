# add-jarvis-outbox — the passkey prompt in a real browser. Business rules E247. The browser's own prompt cannot be driven in headless
# Chrome, so the scenario makes it reject the way a person's Cancel does (a NotAllowedError) and checks what the popup and the proposal do.
@outbox @ai @javascript
Feature: Cancelling the passkey prompt

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera has a passkey "MacBook Touch ID"
    And Meera has drafted capital call reminders for Call 4
    And "Meera Iyer" is signed in to the outbox

  # E247 — Cancel on the browser's prompt: the popup says nothing was sent, the proposal stays open and the draft stays pending
  Scenario: E247 A cancelled passkey prompt sends nothing
    When Meera opens the draft of "Arora Holdings"
    And Meera clicks "Approve" on the draft page
    Then the approval popup is open and names "Arora Holdings"
    When the browser cancels the passkey prompt
    And Meera clicks "Approve with passkey" in the popup
    Then the popup shows "Approval cancelled. Nothing was sent."
    And the draft of "Arora Holdings" is still pending
    And no email was sent
