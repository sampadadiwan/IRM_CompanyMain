# add-jarvis-outbox — Phase 4: the proposal, the confirmation and what it applies (design cards ⑤ ⑥ ⑦).
# Business rules: openspec/changes/add-jarvis-outbox/business-rules.md § 3. Passkeys are the webauthn gem's FakeClient (the real
# ceremony is verified server side); no email leaves the machine. E247 (the browser cancelling the prompt) happens in the
# browser, so it is covered by the @javascript scenario in agent_outbox_approval_browser.feature, not here.
@outbox @ai @rack_test
Feature: Approving drafts with a passkey or a code

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera has a passkey "MacBook Touch ID"
    And Meera has drafted capital call reminders for Call 4
    And "Meera Iyer" is signed in to the outbox
    And Meera has two-factor with an authenticator app

  Scenario: H212 Approve selected with a passkey, holding one in the popup
    Given the remittance of "Nair Family Trust" is paid in full
    And Bhavna Shah's contact has WhatsApp
    When Meera selects the drafts of "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Mehta & Sons, Iyer Ventures" and chooses Hold for "Iyer Ventures"
    Then the popup shows 5 reminder emails going to 9 investor contacts
    When Meera approves with the passkey
    Then the outcome sentence is "5 reminders sent · 1 held."
    And the approval was confirmed by passkey with the passkey "MacBook Touch ID"
    And the drafts of "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Mehta & Sons" are sent
    And the drafts of "Iyer Ventures" are held

  Scenario: H213 The requester approves their own Jarvis drafts when the firm does not require a second person
    When Meera selects the drafts of "Arora Holdings" to approve
    And Meera approves with the passkey
    Then the outcome sentence is "1 reminder sent."
    And the drafts of "Arora Holdings" are sent

  Scenario: E237 A proposal changes nothing
    When Meera selects the drafts of "Anil Kulkarni, Arora Holdings" to approve
    Then the approval is proposed
    And the drafts of "Anil Kulkarni, Arora Holdings" are pending
    And no email was sent

  Scenario: E238 A proposal expires at five minutes
    When Meera selects the drafts of "Arora Holdings" to approve
    And Meera has signed the approval with the passkey
    And the approval clock moves on 5 minutes and 1 seconds
    And Meera submits the signed approval
    Then the confirm was refused with "This approval expired. Review the drafts again."
    And the drafts of "Arora Holdings" are pending
    And no email was sent

  Scenario: E239 A confirmation at 4:59 is accepted
    When Meera selects the drafts of "Arora Holdings" to approve
    And Meera has signed the approval with the passkey
    And the approval clock moves on 4 minutes and 59 seconds
    And Meera submits the signed approval
    Then the drafts of "Arora Holdings" are sent

  Scenario: E240 A new proposal supersedes the old one
    When Meera selects "Anil Kulkarni" and then selects "Arora Holdings"
    Then the first proposal is superseded
    And Meera has 1 proposals still waiting
    When Meera approves the first proposal's assertion after the second was made
    Then the confirm was refused with "This approval has already been used."
    And the drafts of "Anil Kulkarni" are pending

  Scenario: E241 A held draft can be approved
    Given the draft of "Bluepeak Capital" was put on hold
    When Meera selects the drafts of "Bluepeak Capital" to approve
    And Meera approves with the passkey
    Then the drafts of "Bluepeak Capital" are sent

  Scenario: E243 A mixed selection names the draft the user may not send
    Given "Kiran Rao" is an employee of "Demo Capital" with read-only access to Demo Fund II
    When "Kiran Rao" opens the Outbox
    And Kiran selects the drafts of "Iyer Ventures" to approve
    Then the proposal for "Iyer Ventures" is refused with "You can't send reminders for Iyer Ventures."

  Scenario: E244 The code fallback with the authenticator app
    When Meera selects the drafts of "Arora Holdings" to approve
    And Meera asks for a code instead
    Then the popup says "Enter the code from your authenticator app."
    When Meera confirms with the correct code
    Then the approval was confirmed by two-factor code
    And the drafts of "Arora Holdings" are sent

  Scenario: E245 A WhatsApp code is sent but not delivered
    Given Meera has WhatsApp two-factor
    And the WhatsApp sender is a spy
    When Meera selects the drafts of "Arora Holdings" to approve
    And Meera asks for a code instead
    Then the popup says "We sent a code to +91 xxxxxxx805"
    And a WhatsApp code was sent to Meera

  Scenario: E246 No confirmation method means no approving
    Given Meera has neither a passkey nor two-factor
    When Meera selects the drafts of "Arora Holdings" to approve
    Then the popup says "You need a passkey (or two-factor) to approve outbox messages."
    And the popup offers no way to approve
    And the popup links to adding a passkey

  Scenario: X215 A confirmation cannot be used twice
    When Meera selects the drafts of "Arora Holdings" to approve
    And Meera approves with the passkey and keeps the response
    And Meera submits the same passkey response again
    Then the confirm was refused with "This approval has already been used."
    And 2 reminder emails were sent in total

  Scenario: X221 Three wrong codes end the approval
    When Meera selects the drafts of "Arora Holdings" to approve
    And Meera confirms with the wrong code "000001"
    Then the confirm was refused with "Invalid code. 2 attempt(s) remaining."
    When Meera confirms with the wrong code "000002"
    Then the confirm was refused with "Invalid code. 1 attempt(s) remaining."
    When Meera confirms with the wrong code "000003"
    Then the confirm was refused with "Too many wrong codes. Nothing was sent. Start the approval again."
    And the approval is refused
    And 3 wrong-code security events were recorded for Meera
    And the drafts of "Arora Holdings" are pending
    And no email was sent

  # Owner decision (design.md > Decided after review): with maker-checker on, a draft Jarvis made for you needs someone else
  Scenario: H223 Maker-checker on: a second approver confirms the requester's draft
    Given the firm requires a second person to approve
    And "Arjun Rao" is a second company admin of "Demo Capital"
    And Arjun has a passkey "Arjun key"
    And "Arjun Rao" is signed in to the outbox
    When Arjun selects the drafts of "Arora Holdings" to approve
    And Arjun approves with the passkey
    Then the outcome sentence is "1 reminder sent."
    And the drafts of "Arora Holdings" are sent

  Scenario: E282 Maker-checker on: the requester is told to wait for a second approver
    Given the firm requires a second person to approve
    When Meera selects the drafts of "Arora Holdings" to approve
    Then the proposal for "Arora Holdings" is refused with "Waiting for a second approver"
    And the drafts of "Arora Holdings" are pending

  Scenario: X234 Maker-checker on: the requester cannot slip a confirmation past the check
    When Meera selects the drafts of "Arora Holdings" to approve
    And the firm requires a second person to approve
    And Meera approves with the passkey
    Then the outcome sentence is "Arora Holdings not sent: waiting for a second approver."
    And the drafts of "Arora Holdings" are pending
    And no email was sent
