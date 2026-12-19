# add-jarvis-outbox — who can reach which draft, proposal and passkey. Business rules: business-rules.md X208-X214, X216-X219, X222,
# X225, X231, X233, X234 (maker-checker is in agent_outbox_approval.feature). Every request here is made directly, as a crafted
# one would arrive; every refusal says so in words and leaves the draft as it was.
@outbox @security @rack_test
Feature: Outbox isolation

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera has a passkey "MacBook Touch ID"
    And Meera drafts capital call reminders for Call 4

  Scenario: X208 An employee without access to the fund sees none of its drafts
    Given "Dev Patel" is an employee of "Demo Capital" with no access to Demo Fund II
    When "Dev Patel" opens the Outbox
    Then the page lists no drafts
    When "Dev Patel" requests show on the draft of "Arora Holdings"
    Then the outbox response is not found

  Scenario: X209 Another firm cannot reach the draft
    Given "Olivia Park" is a company admin of "Other Capital" with the outbox on
    When "Olivia Park" requests show on the draft of "Arora Holdings"
    Then the outbox response is not found
    When "Olivia Park" requests hold on the draft of "Arora Holdings"
    Then the outbox response is not found
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X210 A read-only employee cannot hold, discard or edit
    Given "Kiran Rao" is an employee of "Demo Capital" with read-only access to Demo Fund II
    When "Kiran Rao" requests hold on the draft of "Arora Holdings"
    Then the outbox request is refused with "You can't send reminders for this remittance."
    When "Kiran Rao" requests discard on the draft of "Arora Holdings"
    Then the outbox request is refused with "You can't send reminders for this remittance."
    When "Kiran Rao" requests edit on the draft of "Arora Holdings"
    Then the outbox request is refused with "You can't send reminders for this remittance."
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X211 A firm without the outbox is told it is not available
    Given the outbox is off for "Demo Capital"
    When "Meera Iyer" opens the Outbox page directly
    Then the outbox page text says "The outbox is not available for your firm."
    And the outbox menu entry is hidden

  Scenario: X212 A crafted update changes only the note
    When "Meera Iyer" updates the draft of "Arora Holdings" sending a status, a hash and an entity
    Then the draft of "Arora Holdings" only has the note "Quick note"

  Scenario: X213 Support signed in as a client may look but not act
    When support signs in as Meera and requests hold on the draft of "Arora Holdings"
    Then the outbox page text says "Outbox messages can't be approved while signed in as another user."
    And the draft of "Arora Holdings" is unchanged and still pending
    When support signs in as Meera and lists the Outbox
    Then the outbox response status is 200

  Scenario: X216 A read-only employee cannot get a proposal made
    Given "Kiran Rao" is an employee of "Demo Capital" with read-only access to Demo Fund II
    When "Kiran Rao" asks directly to approve "Arora Holdings, Iyer Ventures"
    Then the proposal for "Arora Holdings, Iyer Ventures" is refused with "You can't send reminders for"
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X217 Someone else's proposal is not found
    Given "Arjun Rao" is a second company admin of "Demo Capital"
    And Meera has proposed approving "Arora Holdings"
    When "Arjun Rao" confirms Meera's approval
    Then the outbox response is not found
    When "Arjun Rao" fetches the options of Meera's approval
    Then the outbox response is not found
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X218 An assertion signed for one approval is refused on another
    Given Meera has proposed approving "Arora Holdings"
    And "Meera Iyer" is signed in to the outbox
    When Meera signs approval A, a newer proposal B is made, and the assertion for A is submitted to B
    Then the confirm was refused with "This passkey response doesn't match this approval."
    And the draft of "Arora Holdings" is unchanged and still pending
    And no email was sent

  # X219 — a wrong site address, a removed passkey and a counter that went backwards (a, b, c)
  Scenario: X219a An assertion made for another site address is refused
    Given Meera has proposed approving "Arora Holdings"
    And "Meera Iyer" is signed in to the outbox
    When Meera submits an assertion made for another site address
    Then the confirm was refused with "This passkey couldn't be verified."
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X219b A removed passkey confirms nothing
    Given Meera has proposed approving "Arora Holdings"
    And "Meera Iyer" is signed in to the outbox
    When Meera removes the passkey from her account and submits its assertion
    Then the confirm was refused with "This passkey couldn't be verified."
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X219c A counter that went backwards is refused
    Given Meera has proposed approving "Arora Holdings"
    And "Meera Iyer" is signed in to the outbox
    When Meera submits an assertion whose counter went backwards
    Then the confirm was refused with "This passkey couldn't be verified."
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X222 Support signed in as a client cannot start an approval
    When support signs in as Meera and asks to approve "Arora Holdings"
    Then the outbox page text says "Outbox messages can't be approved while signed in as another user."
    And the draft of "Arora Holdings" is unchanged and still pending

  Scenario: X225 A company admin cannot change the allowances
    Given "Arjun Rao" is a second company admin of "Demo Capital"
    When Arjun's company admin update of Demo Capital sends an outbox send allowance of 5
    Then the firm's send allowance is unchanged

  Scenario: X231 A note of another firm is never rendered in an email
    Given "Olivia Park" is a company admin of "Other Capital" with the outbox on
    And "Other Capital" has an outbox draft of her own
    When the mailer is asked to render a reminder naming a draft of Olivia's firm
    Then no note is rendered

  Scenario: X233 Another person's passkey cannot be removed
    Given "Arjun Rao" is a second company admin of "Demo Capital"
    When Arjun deletes Meera's passkey
    Then the outbox response is not found
    And the passkey still exists

  # add-jarvis-outbox phase 6 — the Jarvis tools reach only what the person may reach; they never send.
  @jarvis
  Scenario: X226 With the outbox off a crafted Jarvis outbox call is refused
    Given Meera starts Jarvis at Demo Capital
    And Demo Capital switches the outbox off
    When Jarvis calls the tool "propose_outbox_decision"
    Then the answer for the model says "That lookup is not allowed."
    When Jarvis calls the tool "draft_capital_call_reminders"
    Then the answer for the model says "That lookup is not allowed."
    And every outbox draft is pending
    And no proposal exists

  # (X227 is the scenario in jarvis_outbox.feature; this is the same rule seen from the isolation suite)
  @jarvis
  Scenario: A capital call of another firm cannot be drafted
    Given Meera starts Jarvis at Demo Capital
    When Jarvis drafts the reminders for the call of another firm
    Then the answer for the model says "not found or no access"
    And no outbox draft exists for "Other Investor"

  @jarvis
  Scenario: X230 Another firm's batch reads as not found to Jarvis
    Given "Olivia Park" is a company admin of "Other Capital" with the outbox on
    And Olivia uses Jarvis at Other Capital and has started it
    When Olivia asks Jarvis to list and propose on Meera's batch
    Then Jarvis told Olivia "not found or no access" both times

  # Security row 10 — rate limiting: the confirm and passkey paths are throttled per IP (20 a minute) before any controller runs
  @rack_attack @rack_test
  Scenario: A client posting confirmations in a flood from one IP is throttled
    When 21 confirmations are posted to the Outbox from IP "203.0.113.9"
    Then the last of those confirmations was throttled
