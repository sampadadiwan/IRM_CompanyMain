# Passkey sudo window (docs/security/passkey_sudo_window.md): with the firm's switch on, approving or deleting needs a passkey
# confirmation made in the last 10 minutes. Requests are made in-process with a signed-in session; the passkey is the webauthn
# gem's FakeClient (real signatures, verified server side). The browser prompt itself (Stimulus + the device sheet) is not driven
# here: the repo has no @javascript passkey pattern, so the server rules are what is covered.
@security @auth
Feature: Passkey confirmation before approving or deleting

  Background:
    Given Priya is an employee of Demo Capital who can delete notes and approve approvals
    And Priya has a note "Call back on Friday" and another "Send the deck"
    And an approval "Q4 2026 Drawdown" waits for Priya

  Scenario: S1 Switch off - approving and deleting work exactly as before
    Given Demo Capital has the passkey confirmation switch off
    When Priya deletes the note "Call back on Friday"
    And Priya approves the approval "Q4 2026 Drawdown"
    Then the note "Call back on Friday" is gone
    And the approval "Q4 2026 Drawdown" is approved
    And no passkey prompt was shown
    And Priya has no "passkey.sudo_required" security event
    And Priya's session holds no passkey confirmation

  Scenario: S2 Switch on, no confirmation yet - the delete is held and the prompt replays it
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya deletes the note "Call back on Friday"
    Then the passkey check refuses the request
    And the note "Call back on Friday" is still there
    And the prompt says "Confirm it's you to delete"
    And the prompt re-sends the delete of the note "Call back on Friday"
    And Priya has a "passkey.sudo_required" security event

  Scenario: S3 Confirming with the passkey opens the window and the delete then goes through
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya confirms with her passkey
    Then the confirmation is accepted
    And Priya has a "passkey.sudo_started" security event
    And the passkey "MacBook Touch ID" shows as used just now
    When Priya deletes the note "Call back on Friday"
    Then the note "Call back on Friday" is gone

  Scenario: S4 Inside the window a second approve or delete does not ask again
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya confirms with her passkey
    And Priya approves the approval "Q4 2026 Drawdown"
    And 6 minutes go by on the clock
    And Priya deletes the note "Send the deck"
    Then the approval "Q4 2026 Drawdown" is approved
    And the note "Send the deck" is gone
    And no passkey prompt was shown

  Scenario: S5 After 10 minutes the prompt comes back
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya confirms with her passkey
    And 11 minutes go by on the clock
    And Priya deletes the note "Call back on Friday"
    Then the passkey check refuses the request
    And the note "Call back on Friday" is still there
    And the prompt says "Confirm it's you to delete"

  Scenario: S6 Without a passkey the person is told to add one, even with two-factor on
    Given Demo Capital has the passkey confirmation switch on
    And Priya has two-factor with an authenticator app
    When Priya deletes the note "Call back on Friday"
    Then the passkey check refuses the request
    And the prompt says "Add a passkey to delete"
    And the prompt has no confirm button
    And the note "Call back on Friday" is still there
    When Priya posts an assertion signed by an unregistered authenticator
    Then the confirmation is refused
    And Priya's session holds no passkey confirmation

  Scenario: S7 A challenge works once and only for 2 minutes
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya confirms with her passkey
    And Priya ends the confirmation now
    And Priya sends the same signed answer again
    Then the confirmation is refused
    And Priya's session holds no passkey confirmation
    When Priya asks for a challenge and signs it
    And 3 minutes go by on the clock
    And Priya sends the signed answer
    Then the confirmation is refused
    And Priya's session holds no passkey confirmation

  Scenario: S8 A passkey that belongs to another user is refused
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    And Ravi is an employee of Demo Capital with a passkey "Ravi's phone"
    When Priya asks for a challenge and Ravi's authenticator signs it
    And Priya sends the signed answer
    Then the confirmation is refused
    And Priya's session holds no passkey confirmation
    When Priya deletes the note "Call back on Friday"
    Then the passkey check refuses the request

  Scenario: S9 Support signed in as Priya can never confirm
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    And support is signed in as Priya
    When support deletes the note "Call back on Friday"
    Then the passkey check refuses the request
    And the prompt says "Can't confirm while signed in as another user"
    And the note "Call back on Friday" is still there
    When support asks for a passkey challenge
    Then the passkey check refuses the request
    When support sends a passkey confirmation
    Then the passkey check refuses the request

  Scenario: S10 End now closes the window
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya confirms with her passkey
    And Priya ends the confirmation now
    And Priya deletes the note "Call back on Friday"
    Then the passkey check refuses the request
    And the note "Call back on Friday" is still there
    And Priya has a "passkey.sudo_ended" security event

  Scenario: S11 Housekeeping and page views never ask
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    And Priya has a favorite "Open calls"
    When Priya removes the favorite "Open calls"
    And Priya opens the notes list
    And Priya signs out
    Then no passkey prompt was shown
    And Priya has no "passkey.sudo_required" security event
    And the favorite "Open calls" is gone

  Scenario: S12 Bulk Delete and Approve are held, other bulk actions are not
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya runs the bulk action "Delete" on documents
    Then the passkey check refuses the request
    When Priya runs the bulk action "Approve" on documents
    Then the passkey check refuses the request
    When Priya runs the bulk action "Send Reminder" on documents
    Then the last request was not held for a passkey

  Scenario: S13 JSON callers get passkey_required, bearer-token API callers are not gated
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya deletes the note "Call back on Friday" asking for JSON
    Then the passkey check refuses the request
    And the answer is the error "passkey_required"
    When an API client with a real token deletes the note "Call back on Friday"
    Then the last request was not held for a passkey
    And the note "Call back on Friday" is gone and the answer is a success

  Scenario: S14 A made-up bearer token gets nothing and deletes nothing
    Given Demo Capital has the passkey confirmation switch on
    When an API client with a made-up token deletes the note "Call back on Friday"
    Then the answer is a refusal to sign in
    And the note "Call back on Friday" is still there

  Scenario: S15 The prompt's replay form really performs the delete on the plain page, with form tokens checked
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    And form tokens are checked as in production
    When Priya deletes the note "Call back on Friday" from a page without Turbo
    Then the passkey check refuses the request
    When Priya confirms and the page re-sends the held request
    Then the note "Call back on Friday" is gone

  Scenario: S16 Every routed delete, reject, purge or approve action is held
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    When Priya calls every routed delete, reject, purge and approve action
    Then every one of them was held for a passkey

  Scenario: S17 The Approve button on a document asks for the passkey, then approves
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    And a document "Side Letter" waits for approval
    When Priya clicks Approve on the document "Side Letter"
    Then the passkey check refuses the request
    And the prompt says "Confirm it's you to approve"
    And the document "Side Letter" is not approved
    When Priya confirms with her passkey
    And Priya clicks Approve on the document "Side Letter"
    Then the document "Side Letter" is approved

  Scenario: S18 Ticking Approved on a stakeholder user asks for the passkey
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    And a stakeholder user "lp@example.com" is waiting for access
    When Priya ticks Approved on the stakeholder user "lp@example.com"
    Then the passkey check refuses the request
    And the prompt says "Confirm it's you to approve"
    And the stakeholder user "lp@example.com" is not approved

  Scenario: S19 An ordinary document edit that leaves approval alone does not ask
    Given Demo Capital has the passkey confirmation switch on
    And Priya has a passkey "MacBook Touch ID"
    And a document "Side Letter" waits for approval
    When Priya saves the document "Side Letter" with its name unchanged
    Then the last request was not held for a passkey
