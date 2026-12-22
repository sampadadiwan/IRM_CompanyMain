# Jarvis proposes changes to a capital distribution; only the person's passkey applies them.
# Gemini is never called: the tool calls are posted as the panel posts them. The panel itself, in a real browser, is
# jarvis_distribution_panel.feature. Worked examples H1-H9, E1-E8, X1-X9:
# docs/modules/ai/jarvis/jarvis_distribution_management_design.md
@jarvis @ai @jarvis_distribution @rack_test
Feature: Jarvis manages a capital distribution

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Meera has a passkey "MacBook Touch ID"
    And Meera is an approver
    And "Demo Capital" has the distribution "Distribution 3" of "Demo Fund II" dated 2 days ago, unapproved, with these payments:
      | investor        | gross   | net     | percentage | completed | notice sent |
      | Arora Holdings  | 6000000 | 6000000 | 60         | no        | no          |
      | Bluepeak Family | 4000000 | 4000000 | 40         | no        | no          |
    And Meera uses Jarvis at Demo Capital
    And Meera has started Jarvis

  # H1, H2, H3 — reading
  Scenario: Jarvis says which distributions need work, what is missing and what can be done
    When Jarvis calls "list_distribution_work" with {}
    Then the answer for the model says "Distribution 3"
    And the answer for the model says "approval, payment"
    When Jarvis calls "list_distribution_payment_gaps" on "Distribution 3" with {"gap": "not_completed"}
    Then the answer for the model says "Arora Holdings"
    When Jarvis calls "distribution_options" on "Distribution 3" with {}
    Then the answer for the model says "Approve: can be done now (2 payments)"
    And the answer for the model says "Email investors: It must be approved first."
    And "Distribution 3" is not approved

  # H4, X3 — approve: the proposal alone changes nothing
  Scenario: Approving a distribution
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    Then the answer is for the "outbox" slot
    And the answer for the model says "Nothing has been done yet"
    And the answer for the model says "1.0 crore rupees"
    And "Distribution 3" is not approved
    When Meera opens the proposal
    Then the distribution popup says "Distribution 3 is approved by you"
    When Meera confirms the proposal with her passkey
    Then the distribution popup says "Distribution 3 is approved."
    And "Distribution 3" is approved by Meera
    And no outbox email was sent

  # H5, E3 — only the investor named
  Scenario: Marking one investor's payment completed
    Given "Distribution 3" is already approved
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "mark_payments_completed", "investors": ["Arora"], "said_count": 2}
    Then the answer for the model says "The count differs: this is 1 payment, you said 2."
    When Meera confirms the proposal with her passkey
    Then the completed payments of "Distribution 3" are "Arora Holdings"

  # E10 — a namesake who is already paid must not be swapped for the one who isn't
  Scenario: Two investors share a name and one is already paid
    Given "Distribution 3" is already approved
    And "Distribution 3" also pays "Arora Trust" 1000000, already completed
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "mark_payments_completed", "investors": ["Arora"]}
    Then the answer for the model says "Which Arora: Arora Holdings or Arora Trust?"
    And no distribution proposal exists
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "mark_payments_completed", "investors": ["Arora Trust"]}
    Then the answer for the model says "Arora Trust is already marked completed"

  # E11 — only the payments shown are emailed
  Scenario: Emailing the investors
    Given "Distribution 3" is already approved
    And the payment of "Arora Holdings" in "Distribution 3" is already completed
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "email_investors"}
    Then the answer for the model says "1 investor emailed about 1 payment"
    When Meera confirms the proposal with her passkey
    Then the emails were started for only "Arora Holdings"

  # H6 — all of them
  Scenario: Marking every payment completed
    Given "Distribution 3" is already approved
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "mark_payments_completed"}
    And Meera confirms the proposal with her passkey
    Then the completed payments of "Distribution 3" are "Arora Holdings, Bluepeak Family"

  # H7 — a new distribution, shares worked out first
  Scenario: Creating a distribution
    When Jarvis proposes the new distribution "Distribution 4" of "Demo Fund II" with an income of 1000000
    Then the answer for the model says "Creating it does not approve it"
    And "Distribution 4" does not exist
    When Meera confirms the proposal with her passkey
    Then "Distribution 4" exists with an income of 1000000 and is not approved

  # H8 — rename
  Scenario: Renaming a distribution
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "edit_details", "title": "Exit proceeds"}
    And Meera confirms the proposal with her passkey
    Then "Exit proceeds" is not approved

  # E1, E2, E4 — refused in words, and nothing is proposed
  Scenario Outline: What Jarvis may not propose
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with <args>
    Then the answer for the model says "<reason>"
    And no distribution proposal exists

    Examples:
      | args                                                           | reason                                  |
      | {"action": "email_investors"}                                  | It must be approved first.              |
      | {"action": "approve", "investors": ["Arora"]}                  | only mark_payments_completed            |
      | {"action": "mark_payments_completed", "investors": []}         | leave it out for every unpaid payment   |
      | {"action": "mark_payments_completed", "title": "x"}            | for edit_details only                   |
      | {"action": "edit_details"}                                     | Say the new name or the new date.       |
      | {"action": "delete"}                                           | action must be one of                   |

  # E5 — a figure moved between the card and the tap
  Scenario: The figures change after Meera was shown them
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    And the payment of "Arora Holdings" in "Distribution 3" becomes 7000000
    And Meera confirms the proposal with her passkey
    Then the distribution popup says "The distribution changed after you were shown it"
    And "Distribution 3" is not approved

  # E6, E7, E8 — one live proposal, used once, for five minutes
  Scenario: A replaced, used or old proposal does nothing
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    And Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "edit_details", "title": "Exit proceeds"}
    And Meera confirms the first proposal with her passkey
    Then the distribution popup says "already been used or replaced"
    When 6 minutes pass
    And Meera confirms the proposal with her passkey
    Then the distribution popup says "This proposal expired"
    And "Distribution 3" is not approved

  # X4 — an answer signed for one proposal can't confirm another
  Scenario: A passkey answer for another proposal
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "edit_details", "title": "Exit proceeds"}
    And Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    And Meera confirms the proposal with the answer she signed for the first one
    Then the distribution popup says "That passkey answer was for something else"
    And "Distribution 3" is not approved

  # X5 — maker-checker is the page's own rule
  Scenario: The person who prepared it cannot approve it through Jarvis
    Given the firm requires a second person to approve
    And Meera prepared "Distribution 3"
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    Then the answer for the model says "requires a second person to approve"
    And no distribution proposal exists

  # X6 — access taken away between the card and the tap
  Scenario: Meera loses the Approver role before confirming
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    And Meera is no longer an approver
    And Meera confirms the proposal with her passkey
    Then the distribution popup says "Approving needs the Approver role"
    And "Distribution 3" is not approved

  # X1, X7 — another firm's distribution, and a colleague's proposal
  Scenario: Other people's records
    Given "Other Capital" has the distribution "Other Distribution" of "Other Fund" dated 2 days ago, unapproved, with these payments:
      | investor       | gross | net | percentage | completed | notice sent |
      | Other Investor | 100   | 100 | 100        | no        | no          |
    When Jarvis calls "propose_distribution_action" on "Other Distribution" with {"action": "approve"}
    Then the answer for the model says "not found or no access"
    And no distribution proposal exists
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    And a colleague opens Meera's proposal
    Then the colleague gets "Not found"

  # X8 — enable_jarvis is the one switch: off, nothing is offered and an open card can't be confirmed
  Scenario: Jarvis is switched off for the firm
    Then the declared tools include "propose_distribution_action"
    And the instruction says "Managing capital distributions"
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"}
    And CapHive switches Jarvis off for Demo Capital
    Then the declared tools do not include "propose_distribution_action"
    And the instruction does not say "Managing capital distributions"
    When Meera opens the proposal
    Then the distribution popup says "Managing distributions with Jarvis is not available to you."
    When Meera confirms the proposal with her passkey
    Then the distribution popup says "Managing distributions with Jarvis is not available to you."
    And "Distribution 3" is not approved
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "edit_details", "title": "Exit proceeds"}
    Then 1 distribution proposal exists

  # X9 — a browser retry of one call
  Scenario: The same call sent twice proposes once
    When Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"} as call "same"
    And Jarvis calls "propose_distribution_action" on "Distribution 3" with {"action": "approve"} as call "same"
    Then the answer for the model says "already done"
    And 1 distribution proposal exists
