@funds
Feature: Fund ledger — Setup wizard
  Setting up the ledger is four questions (fund-ledger-simplify K9): Which accounts? → Your bank, and is each bill paid
  or owed? → Books beginning from, and opening balances → Anything counted twice? (then Switch on). The open question
  shows in full, the others as one line each. Where a fund is in it is worked out from its data, so leaving and coming
  back reopens at the right question; old six-step links redirect to the question that now asks them. Question 1 posts
  to the settings' own template / copy actions.
  Mock: openspec/changes/fund-ledger-derived/mocks/simplify/07_setup.html. Guide: docs/user_guides/fund_ledger_user_guide.md
  (Setting up a fund). Amounts are in ₹ lakh unless a step says rupees.

  Background:
    Given Alpha AIF I is set up for the ledger
    And I am logged in as Meera for the ledger

  # W1 — Happy path: a fund with no accounts starts on question 1; a template creates its chart and moves on to question 2
  @rack_test
  Scenario: W1 Start from a template
    Given Golden Capital has a fund "Alpha AIF II" with no statement accounts
    When I open the setup wizard of "Alpha AIF II"
    Then the setup wizard is on step "accounts"
    When I use the template "indian_aif" in the setup wizard
    Then the setup wizard is on step "bank"
    And "Alpha AIF II" has 24 statement accounts and 11 system accounts

  # W2 — Happy path: question 2 suggests each system account by name, with how sure it is; saving sets them (and the
  #      paid / owed table) and moves on to question 3
  @rack_test
  Scenario: W2 System accounts suggested by name
    When I open the setup wizard on step "bank"
    Then the setup wizard is on step "bank"
    And the system account "drawdown_receivable" is suggested as "Drawdown receivable" with "same name"
    And the system account "bank" is suggested as "HDFC Current A/c 0123" with "similar name"
    And the system account "contributions" is suggested as "Unit capital contributed" with "similar name"
    When I save the step
    Then the setup wizard is on step "opening"
    And the Bank system account of "Alpha AIF I" is "HDFC Current A/c 0123"

  # W3 — Edge case: "Create new" uses the fund's account of that exact name rather than making a second one, else
  #      creates it — here Distributions doesn't exist yet and is created as a capital account
  @rack_test
  Scenario: W3 Create new for a system account
    When I open the setup wizard on step "bank"
    And I choose "+ Create new" for the system account "distributions"
    And I save the step
    Then the "distributions" system account is a new "capital" account "Distributions"

  # W4 — Happy path: question 2's paid / owed table, one account owed (to Payables), the others left as they are
  @rack_test
  Scenario: W4 Offset accounts, one owed
    Given the ledger system accounts are set
    And the account "Directors' fees" of type "expense" has no settles-against rule
    When I open the setup wizard on step "bank"
    And I mark "Directors' fees" as owed to "Payables" in the setup wizard
    And I save the step
    Then "Directors' fees" of "Alpha AIF I" settles against "Payables"
    And "Professional fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"
    And the setup wizard is on step "opening"

  # W5 — Happy path: "All paid from the bank" sets every income and expense account to the Bank
  @rack_test
  Scenario: W5 All paid from the bank
    Given the ledger system accounts are set
    And the account "Directors' fees" of type "expense" has no settles-against rule
    And the account "Legal fees" of type "expense" has no settles-against rule
    When I open the setup wizard on step "bank"
    And I click "All paid from the bank" in the setup wizard
    Then "Directors' fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"
    And "Legal fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"
    And "Management fee" of "Alpha AIF I" settles against "HDFC Current A/c 0123"

  # W6 — Happy path: question 3, the start date (Books beginning from) from the financial-year list and the bank
  #      statement balance from the fund's own uploads, saved as a draft before any opening balances are typed
  @rack_test
  Scenario: W6 Start date and bank
    Given an account entry "Cash In Hand" "Cash In Hand" of "30" on "2026-03-31"
    When I open the setup wizard on step "opening"
    And I choose the start date "2026-04-01" and the bank entry "Cash In Hand · Cash In Hand" in the setup wizard
    And I save the step as a draft
    Then the setup wizard is on step "review"
    And the bank statement balance is "Cash In Hand" "Cash In Hand"
    And the ledger is set to start on "2026-04-01"

  # W7 — Happy path: question 3, the audited Balance Sheet laid out as one; balanced, it is sent to the approvers
  @javascript
  Scenario: W7 Opening balance sent for approval
    Given the ledger system accounts are set
    When I open the setup wizard on step "opening"
    And I type the opening balances in the setup wizard:
      | account                  | lakh |
      | HDFC Current A/c 0123    | 50   |
      | Investments – cost       | 400  |
      | Fair value adjustment    | 30   |
      | Payables                 | 5    |
      | Unit capital contributed | 450  |
      | Accumulated P&L          | 25   |
    Then the opening balance line says "Balanced"
    When I click "Send for approval and continue" in the setup wizard
    Then the setup wizard is on step "review"
    And the opening balance is waiting for approval
    And Ravi's fund ledger notification says "is waiting for your approval"

  # W8 — Edge case: while the opening balance waits, question 4 lists it as the one thing left, Switch on is off, and
  #      Remind approvers tells them again; once approved, Switch on is offered
  @rack_test
  Scenario: W8 Review while the opening balance waits
    Given the ledger system accounts are set
    And the opening balance is entered but not approved
    And the opening balance is submitted for approval
    When I open the setup wizard on step "review"
    Then the review lists "Approve the opening balance first"
    And Switch on is greyed out in the setup wizard
    When I click "Remind approvers" in the setup wizard
    Then I see "Approvers were reminded."
    And Ravi has 2 fund ledger notifications
    Given the waiting opening balance is approved
    When I open the setup wizard on step "review"
    Then Switch on is offered in the setup wizard

  # W10 — Edge case: a link to the wizard without a step opens question 1, wherever the fund is
  @rack_test
  Scenario: W10 The wizard opens at step 1
    When I open the setup wizard
    Then the setup wizard is on step "accounts"

  # W9 — Happy path: ⚙ Setup shows where setup stands and opens that question; leaving loses nothing
  @rack_test
  Scenario: W9 Continue setup from Setup
    When I open the ledger Setup
    Then Setup says "1 of 4 questions answered · next: Your bank, and is each bill paid or owed?"
    When I click "Continue setup" on Setup
    Then the setup wizard is on step "bank"

  # E96 — Edge case: a link from before the rework (six steps) lands on the question that now asks it
  @rack_test
  Scenario Outline: E96 Old step links redirect to the question that now asks them
    When I open the setup wizard on step "<old>"
    Then the setup wizard is on step "<new>"

    Examples:
      | old             | new     |
      | system_accounts | bank    |
      | offsets         | bank    |
      | start_date      | opening |
