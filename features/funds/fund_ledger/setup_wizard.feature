Feature: Fund ledger — Setup wizard
  Setting up the ledger is a six-step wizard, one question per screen: Accounts → System accounts → Offset accounts →
  Start date & bank → Opening balance → Review & switch on. Where a fund is in it is worked out from its data, so
  leaving and coming back reopens at the right step. Steps 1 and 3 reuse the Overview's own actions.
  Mock: openspec/changes/fund-ledger-derived/mocks/setup_wizard.html. Guide: docs/user_guides/fund_ledger_user_guide.md
  (Setting up a fund). Amounts are in ₹ lakh unless a step says rupees.

  Background:
    Given Alpha AIF I is set up for the ledger
    And I am logged in as Meera for the ledger

  # W1 — Happy path: a fund with no accounts starts on step 1; a template creates its chart and moves on to step 2
  @rack_test
  Scenario: W1 Start from a template
    Given Golden Capital has a fund "Alpha AIF II" with no statement accounts
    When I open the setup wizard of "Alpha AIF II"
    Then the setup wizard is on step "accounts"
    When I use the template "indian_aif" in the setup wizard
    Then the setup wizard is on step "system_accounts"
    And "Alpha AIF II" has 24 statement accounts and 11 system accounts

  # W2 — Happy path: step 2 suggests each system account by name, with how sure it is; saving sets them and moves on
  @rack_test
  Scenario: W2 System accounts suggested by name
    When I open the setup wizard on step "system_accounts"
    Then the setup wizard is on step "system_accounts"
    And the system account "drawdown_receivable" is suggested as "Drawdown receivable" with "same name"
    And the system account "bank" is suggested as "HDFC Current A/c 0123" with "similar name"
    And the system account "contributions" is suggested as "Unit capital contributed" with "similar name"
    When I save the step
    Then the setup wizard is on step "offsets"
    And the Bank system account of "Alpha AIF I" is "HDFC Current A/c 0123"

  # W3 — Edge case: "Create new" uses the fund's account of that exact name rather than making a second one, else
  #      creates it — here Distributions doesn't exist yet and is created as a capital account
  @rack_test
  Scenario: W3 Create new for a system account
    When I open the setup wizard on step "system_accounts"
    And I choose "+ Create new" for the system account "distributions"
    And I save the step
    Then the "distributions" system account is a new "capital" account "Distributions"

  # W4 — Happy path: step 3, one account owed (to Payables), the others left as they are
  @rack_test
  Scenario: W4 Offset accounts, one owed
    Given the ledger system accounts are set
    And the account "Directors' fees" of type "expense" has no settles-against rule
    When I open the setup wizard on step "offsets"
    And I mark "Directors' fees" as owed to "Payables" in the setup wizard
    And I save the step
    Then "Directors' fees" of "Alpha AIF I" settles against "Payables"
    And "Professional fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"
    And the setup wizard is on step "start_date"

  # W5 — Happy path: "All paid from the bank" sets every income and expense account to the Bank
  @rack_test
  Scenario: W5 All paid from the bank
    Given the ledger system accounts are set
    And the account "Directors' fees" of type "expense" has no settles-against rule
    And the account "Legal fees" of type "expense" has no settles-against rule
    When I open the setup wizard on step "offsets"
    And I click "All paid from the bank" in the setup wizard
    Then "Directors' fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"
    And "Legal fees" of "Alpha AIF I" settles against "HDFC Current A/c 0123"
    And "Management fee" of "Alpha AIF I" settles against "HDFC Current A/c 0123"

  # W6 — Happy path: step 4, the start date from the financial-year list and the bank statement balance from the
  #      fund's own uploads
  @rack_test
  Scenario: W6 Start date and bank
    Given an account entry "Cash In Hand" "Cash In Hand" of "30" on "2026-03-31"
    When I open the setup wizard on step "start_date"
    And I choose the start date "2026-04-01" and the bank entry "Cash In Hand · Cash In Hand" in the setup wizard
    And I save the step
    Then the setup wizard is on step "opening"
    And the bank statement balance is "Cash In Hand" "Cash In Hand"
    And the ledger is set to start on "2026-04-01"

  # W7 — Happy path: step 5, the audited Balance Sheet laid out as one; balanced, it is sent to the approvers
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

  # W8 — Edge case: while the opening balance waits, Review lists it as the one thing left, Switch on is off, and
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

  # W10 — Edge case: a link to the wizard without a step opens step 1, wherever the fund is
  @rack_test
  Scenario: W10 The wizard opens at step 1
    When I open the setup wizard
    Then the setup wizard is on step "accounts"

  # W9 — Happy path: the Overview shows where setup stands and opens that step; leaving loses nothing
  @rack_test
  Scenario: W9 Continue setup from the Overview
    When I open the Ledger tab
    Then the Overview says "Set up the ledger — step 2 of 6: System accounts"
    When I click "Continue setup" on the Overview
    Then the setup wizard is on step "system_accounts"
