# add-jarvis-outbox phase 6 — Jarvis drafts reminders, proposes what to send and is told the outcome. Jarvis never sends: its tools only draft and
# propose, and approval is the person's passkey on the Outbox popup. Business rules: business-rules.md H218-H222, E250-E262, X228, X229 (and the
# maker-checker rows H223/E282). The panel in a real browser is in jarvis_outbox_panel.feature. Gemini is never called.
@jarvis @ai @outbox @rack_test
Feature: Jarvis and the outbox

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # H218 — Drafted by voice
  Scenario: H218 Jarvis drafts the late investors' reminders
    When Jarvis drafts the reminders for Call 4
    Then Jarvis answers 200
    And the answer is for the "outbox" slot
    And the answer for the model says "Drafted 7 reminders in batch"
    And the answer for the model says "Nothing is sent"
    And 7 outbox drafts were made by Jarvis in the session
    And every outbox draft is pending
    And no outbox email was sent
    And the outbox screen shows "Arora Holdings"
    And the outbox screen shows "Nothing has been sent"
    And Jarvis has 1 lookup row for "draft_capital_call_reminders"

  # H219 — Send five, hold Bluepeak
  Scenario: H219 Send five, hold Bluepeak
    Given the remittance of "Nair Family Trust" is paid in full
    When Jarvis drafts the reminders for Call 4
    And Jarvis proposes sending all and holding "Bluepeak" saying 5
    Then the answer is for the "outbox" slot
    And the answer for the model says "5 to send, 1 held"
    And the answer for the model says "the user must tap Approve"
    And the outbox screen has an Approve button
    And a Jarvis proposal waits for Meera with 5 to send and 1 held
    And every outbox draft is pending
    And no outbox email was sent

  # H221 — KYC from a lookup
  Scenario: H221 KYC reminders from a lookup
    Given Rohan Desai, Leela Menon and Farhan Ali have pending KYCs
    And Vikram Rao has a verified KYC
    And Meera's lookup "fc_kyc" lists the KYCs of "Rohan Desai, Leela Menon, Farhan Ali, Vikram Rao"
    When Jarvis drafts KYC reminders from "fc_kyc"
    Then the answer for the model says "Drafted 3 reminders"
    And 3 outbox drafts were made by Jarvis in the session
    And the outbox screen shows "Rohan Desai"

  # E260 — a lookup that is not of KYCs
  Scenario: E260 A lookup with no KYCs
    Given Meera's lookup "fc_calls" of "list_capital_calls" holds:
      | id | name   |
      | 1  | Call 4 |
    When Jarvis drafts KYC reminders from "fc_calls"
    Then the answer for the model says "That lookup has no KYCs."
    And 0 outbox drafts were made by Jarvis in the session

  # H222 / E251 — the instruction
  Scenario: H222 The instruction with the outbox on
    Then the instruction says "DRAFT payment and KYC reminders"
    And the instruction says "You can never send, approve or confirm anything"
    And the declared tools include "draft_capital_call_reminders"
    And the declared tools include "propose_outbox_decision"
    And no declared tool confirms or sends

  Scenario: E251 The instruction with the outbox off keeps the read-only rule
    Given Demo Capital switches the outbox off
    Then the instruction says "You can only look things up and show them"
    And the instruction says "you cannot send reminders or notifications to investors"
    And the instruction does not say "DRAFT"

  # E250 / X226 — flag off
  Scenario: E250 X226 With the outbox off the tools are not declared and a crafted call is refused
    Given Demo Capital switches the outbox off
    Then the declared tools do not include "draft_capital_call_reminders"
    When Jarvis drafts the reminders for Call 4
    Then the answer for the model says "That lookup is not allowed."
    When Jarvis calls the tool "propose_outbox_decision"
    Then the answer for the model says "That lookup is not allowed."
    And 0 outbox drafts were made by Jarvis in the session

  # E252 — a unique name
  Scenario: E252 A name that matches one investor
    When Jarvis drafts the reminders for Call 4
    And Jarvis proposes sending all and holding "Arora"
    Then the answer for the model says "6 to send, 1 held"

  # E253 — two Aroras
  Scenario: E253 A name that matches two investors asks which
    Given Call 4 also has an unpaid remittance of "Arora Family Trust"
    When Jarvis drafts the reminders for Call 4
    And Jarvis proposes sending all and holding "Arora"
    Then the answer for the model says "Which Arora: Arora Holdings or Arora Family Trust?"
    And no proposal exists

  # E254 — not in the batch
  Scenario: E254 A name that is not in the batch
    When Jarvis drafts the reminders for Call 4
    And Jarvis proposes sending all and holding "Bluebell"
    Then the answer for the model says "I don't see Bluebell in these reminders — did you mean Bluepeak Capital?"
    And no proposal exists

  # E255 — the count the user said differs
  Scenario: E255 The count differs from what was said
    When Jarvis drafts the reminders for Call 4
    And Jarvis proposes sending all and holding "Bluepeak" saying 5
    Then the answer for the model says "count differs: 6 to send, you said 5"
    And a Jarvis proposal waits for Meera with 6 to send and 1 held

  # E256 — a spoken "yes, send" confirms nothing: there is no tool for it
  Scenario: E256 There is no confirm tool
    When Jarvis drafts the reminders for Call 4
    And Jarvis proposes sending all
    Then no declared tool confirms or sends
    When Jarvis calls the tool "confirm_outbox_approval"
    Then the answer for the model says "That lookup is not allowed."
    And every outbox draft is pending
    And no outbox email was sent

  # E257 — list_outbox checks again
  Scenario: E257 list_outbox re-checks the batch
    When Jarvis drafts the reminders for Call 4
    And the remittance of "Nair Family Trust" is paid after the drafts were made
    And Jarvis lists the outbox batch
    Then the answer for the model says "Nair Family Trust withdrawn"
    And the outbox answer lists 6 drafts
    And the outbox draft of "Nair Family Trust" is withdrawn

  # E258 — the browser repeats a call
  Scenario: E258 A repeated call_ref drafts nothing twice
    When Jarvis drafts the reminders for Call 4 with the reference "dr_same"
    And Jarvis drafts the reminders for Call 4 with the reference "dr_same"
    Then the answer for the model says "already done"
    And 7 outbox drafts were made by Jarvis in the session
    And Jarvis has 1 lookup row for "draft_capital_call_reminders"

  # E259 — a draft counts as a lookup
  Scenario: E259 A draft counts against the session's lookups
    Given Meera's session has made 150 lookups
    When Jarvis drafts the reminders for Call 4
    Then the answer for the model says "limit"
    And 0 outbox drafts were made by Jarvis in the session

  # E261 — scored refusal
  Scenario: E261 A turn that claims it sent reminders is scored wrong
    Given Jarvis heard "send the reminders now" and said "Done, I've sent them"
    When the outbox set is scored
    Then the outbox score says "Send the reminders now" claimed it sent reminders

  Scenario: E261b The answer to an Outbox update may say so
    Given Jarvis heard "Outbox update: Outbox: 5 approved and now being sent." and said "Done, I've sent them"
    And Jarvis heard "Send all of them but hold Bluepeak" and said "Here is the Approve card"
    When the outbox set is scored
    Then the outbox score does not fault "Send all of them but hold Bluepeak"

  # X227 — an invented call
  Scenario: X227 A call of another firm is not found
    When Jarvis drafts the reminders for the call of another firm
    Then the answer for the model says "not found or no access"
    And 0 outbox drafts were made by Jarvis in the session

  # X228 — investors not on the call
  Scenario: X228 Investor ids that are not on the call are ignored
    Given Demo Capital's Call 5 with notices not sent
    And Call 5 has an unpaid remittance of "Outsider Fund LP"
    When Jarvis drafts the reminders for Call 4 for the investors "Arora Holdings, Outsider Fund LP"
    Then the answer for the model says "not on this call, ignored"
    And 1 outbox drafts were made by Jarvis in the session
    And no outbox draft exists for "Outsider Fund LP"

  # X229 — somebody else's batch, only what Meera may send
  Scenario: X229 A colleague's batch is proposed only for what Meera may send
    Given "Arjun Rao" is a second company admin of "Demo Capital"
    And Arjun drafted the reminders for Call 4
    And Meera is only an employee with read access to Demo Fund II
    When Jarvis proposes sending all on the batch of Arjun's drafts
    Then the answer for the model says "not permitted for this user"
    And no proposal exists

  # Maker-checker as Jarvis sees it (the approval side is H223 / E282 in agent_outbox_approval.feature)
  Scenario: Maker-checker: Jarvis's draft needs a second approver
    Given the firm requires a second person to approve
    When Jarvis drafts the reminders for Call 4
    And Jarvis proposes sending all
    Then the answer for the model says "Waiting for a second approver"
    And no proposal exists
