# F1 — Payout file format: NACHA setup and second-person confirmation (phase 1).
# Worked examples: openspec/changes/distribution-payout-files/business-rules.md §1–§2 (Shared setup there).
# Dates on screen are "today" in the active locale's format; the business rules show them as Dec 10, 2026.
@payout_files
Feature: Payout file format — NACHA settings and confirmation
  A fund's admin sets up the NACHA file its bank accepts; another approver confirms each change before any
  payout file can be written with it.

  Background:
    Given the Alpha Capital payout setup

  # H1 — Happy path: an unset USD fund offers NACHA (selected) and Bank template, from the fund's Actions menu
  Scenario: Admin opens an unset fund
    Given payout user "Meera" is signed in
    When "Meera" opens the fund "Alpha Growth Fund I"
    Then the fund's Actions menu has a "Payout File Format" item
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then the payout format badge says "No format"
    And the payout format choice "NACHA (US ACH)" is selected
    And the payout format choice "Bank template" can be chosen

  # X37 — Error case: payout files are US-only; on the India server the menu item is hidden and the page refused
  Scenario: Payout files are not offered on a non-US server
    Given this server is the India deployment
    And payout user "Meera" is signed in
    When "Meera" opens the fund "Alpha Growth Fund I"
    Then the fund's Actions menu has no "Payout File Format" item
    When "Meera" opens the payout file format page of "Alpha Growth Fund I" by its address
    Then the payout page is refused with "Access Denied"

  # E1 — Edge case: a non-USD fund cannot use NACHA
  Scenario: NACHA disabled for a non-USD fund
    Given payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Bharat Fund II"
    Then the payout format choice "NACHA (US ACH)" is disabled with the tooltip "NACHA files are for US dollar payments only"
    And the payout format choice "Bank template" is selected

  # H3 — Happy path: the firm's account types are pre-filled
  Scenario: Account types pre-filled from the firm's list
    Given payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then the account types are paid as:
      | Savings Account | Savings |
      | Current Account | Checking |
      | NRO Account     | Not ACH |

  # E7 — Edge case: a firm with no account-type setting gets the KYC form's default list
  Scenario: Default account types when the firm has none
    Given the firm "Alpha Capital" has no account type setting
    And payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then the account types are paid as:
      | Savings Account                     | Savings  |
      | Current Account                     | Checking |
      | Non-Resident Ordinary (NRO) Account | Not ACH  |
      | Non-Resident External (NRE) Account | Not ACH  |
      | Foreign Bank Account                | Not ACH  |
      | Other                               | Not ACH  |

  # E8 — Edge case: the pre-fill ignores case
  Scenario: Pre-fill is case-insensitive
    Given the firm "Alpha Capital" has the account types "SAVINGS, Checking Account, current a/c"
    And payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then the account types are paid as:
      | SAVINGS          | Savings  |
      | Checking Account | Checking |
      | current a/c      | Checking |

  # E4 — Edge case: the company name starts as the fund name cut to 16 characters
  # E10 — Edge case: only the IFSC/SWIFT box and bank-code payout fields are offered as the routing source
  Scenario: First-time defaults and the routing source list
    Given payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then the payout format field "Company name" holds "ALPHA GROWTH FUN"
    And the routing number field offers exactly "ABA Routing Number" and the IFSC/SWIFT box

  # H2 — Happy path: valid NACHA settings are saved and wait for a second approver
  # E2 — Edge case: a routing number typed with spaces is stored without them
  # H8 — Happy path: the other approvers are told once; the maker is not
  Scenario: Valid NACHA settings saved
    Given payout user "Meera" is signed in
    When "Meera" saves the NACHA payout format of "Alpha Growth Fund I" with:
      | Bank routing number  | 021 000 021          |
      | Bank name            | FIRST BANK OF AUSTIN |
      | Company ID           | 1234567890           |
      | Company name         | ALPHA GROWTH I       |
      | Entry description    | DISTRIB              |
      | Routing number field | ABA Routing Number   |
    Then the payout format page says "Saved — awaiting confirmation by another approver."
    And the payout format badge says "Awaiting confirmation"
    And the payout format note says "Changed by Meera Shah on {today}"
    And the payout format note says "Anil Rao and Ravi Menon were notified"
    And the stored payout format of "Alpha Growth Fund I" has the bank routing number "021000021"
    And "Anil" has 1 email "Payout file format for Alpha Growth Fund I needs a second approver"
    And "Ravi" has 1 email "Payout file format for Alpha Growth Fund I needs a second approver"
    And "Anil" has 1 bell "Payout file format for Alpha Growth Fund I needs a second approver"
    And "Meera" has 0 emails "Payout file format for Alpha Growth Fund I needs a second approver"
    And "Priya" has 0 emails "Payout file format for Alpha Growth Fund I needs a second approver"

  # E3 — Edge case: a 16-character company name is accepted
  # E5 — Edge case: a 10-character entry description is accepted
  # E6 — Edge case: the KYC's IFSC/SWIFT box may be the routing source
  Scenario: Values at the NACHA limits are accepted
    Given payout user "Meera" is signed in
    When "Meera" saves the NACHA payout format of "Alpha Growth Fund I" with:
      | Bank routing number  | 021000021            |
      | Bank name            | FIRST BANK OF AUSTIN |
      | Company ID           | 1234567890           |
      | Company name         | ALPHA GROWTH FND     |
      | Entry description    | DISTRIB Q3           |
      | Routing number field | IFSC/SWIFT box       |
    Then the payout format badge says "Awaiting confirmation"
    And the stored payout format of "Alpha Growth Fund I" has the company name "ALPHA GROWTH FND"

  # H4 — Happy path: the balancing debit keeps the fund's account encrypted; the page shows its last 4 only
  # and the audit shows it filtered
  Scenario: Balancing debit saved
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Meera" is signed in
    When "Meera" turns on the balancing debit of "Alpha Growth Fund I" with the fund account "88004400"
    Then the payout format badge says "Awaiting confirmation"
    And the payout format page shows the saved fund account "••4400"
    And the payout format page does not show "88004400"
    And the latest audit of the payout format of "Alpha Growth Fund I" shows the fund account number filtered

  # X2 — Error case: the routing number fails the ABA check digit
  # X3 — Error case: a 17-character company name
  # X4 — Error case: a blank entry description
  # X7 — Error case: a balancing debit without the fund account
  Scenario Outline: NACHA settings refused on the page
    Given payout user "Meera" is signed in
    When "Meera" saves the NACHA payout format of "Alpha Growth Fund I" with:
      | Bank routing number  | <routing>            |
      | Bank name            | FIRST BANK OF AUSTIN |
      | Company ID           | 1234567890           |
      | Company name         | <company>            |
      | Entry description    | <description>        |
      | Routing number field | ABA Routing Number   |
      | Balancing debit      | <debit>              |
    Then the payout format page shows the error "<error>"
    And "Alpha Growth Fund I" has no stored payout format

    Examples:
      | routing   | company            | description | debit | error                                                     |
      | 021000022 | ALPHA GROWTH I     | DISTRIB     | off   | 021000022 is not a valid ABA routing number               |
      | 021000021 | ALPHA GROWTH FUNDS | DISTRIB     | off   | Company name is too long (maximum is 16 characters)       |
      | 021000021 | ALPHA GROWTH I     |             | off   | Entry description can't be blank                          |
      | 021000021 | ALPHA GROWTH I     | DISTRIB     | on    | Fund account number can't be blank                        |

  # X1 — Error case: NACHA on a non-USD fund by a direct request
  # X5 — Error case: a routing source that is not a marked payout field
  # X6 — Error case: a routing source marked as an account identifier, not a bank code
  # X8 — Error case: an unknown account-type choice
  Scenario Outline: NACHA settings refused on a direct request
    When "Meera" sends a payout format change for "<fund>" directly with "<param>" set to "<value>"
    Then the payout request is refused with "<error>"
    And "<fund>" has no stored payout format

    Examples:
      | fund                | param                            | value       | error                                                                       |
      | Bharat Fund II      | kind                             | nacha       | NACHA files are for US dollar payments only                                 |
      | Alpha Growth Fund I | routing_source                   | field:notes | Routing number field must be the IFSC/SWIFT box or a bank-code payout field |
      | Alpha Growth Fund I | routing_source                   | field:iban  | Routing number field must be the IFSC/SWIFT box or a bank-code payout field |
      | Alpha Growth Fund I | account_type_map.Savings Account | wire        | Account type map: wire is not Checking, Savings or Not ACH                  |

  # H7 — Happy path: another approver confirms; the popup says what becomes active and who made it
  Scenario: Another approver confirms
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Anil" is signed in
    When "Anil" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Anil" opens the Confirm Format popup
    Then the confirm popup says "NACHA (US ACH) becomes active"
    And the confirm popup says "Made by Meera Shah on {today}"
    And the confirm popup says "Bank routing number: 021000021"
    When "Anil" confirms the payout format in the popup
    Then the payout format page says "Payout file format confirmed."
    And the payout format badge says "Active"
    And the payout format note says "Confirmed by Anil Rao on {today}"

  # X38 — Error case: a save made after the popup opened is not confirmed unseen
  Scenario: Changed again while confirming
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Anil" is signed in
    When "Anil" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Anil" opens the Confirm Format popup
    And "Meera" saves the entry description "DIVIDEND" for "Alpha Growth Fund I" meanwhile
    And "Anil" confirms the payout format in the popup
    Then the payout format page says "The format was changed again after you opened Confirm. Nothing was confirmed — check the changes and confirm again."
    And the payout format badge says "Awaiting confirmation"

  # E88 — Edge case: a new fund account shows in the popup as changed, never as digits
  Scenario: Fund account changed after confirmation
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format with the fund account "88004400" confirmed by "Anil"
    And payout user "Meera" is signed in
    When "Meera" turns on the balancing debit of "Alpha Growth Fund I" with the fund account "99112233"
    And payout user "Anil" is signed in
    And "Anil" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Anil" opens the Confirm Format popup
    Then the confirm popup says "Fund account number changed"
    And the confirm popup does not say "99112233"

  # E19 — Edge case: the maker sees Confirm Format greyed with the reason
  Scenario: Maker cannot confirm on the page
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then the Confirm Format button is greyed with the tooltip "You changed this format. Another approver must confirm it."

  # X17 — Error case: the maker confirms by a direct request
  # X18 — Error case: a user without the Approver role confirms by a direct request
  Scenario Outline: Confirmation refused on a direct request
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    When "<user>" confirms the payout format of "Alpha Growth Fund I" directly
    Then the payout request is refused
    And the payout format of "Alpha Growth Fund I" is still awaiting confirmation with no confirmation audit

    Examples:
      | user  |
      | Meera |
      | Priya |

  # X19 — Error case: nothing to confirm once the format is active
  Scenario: Nothing to confirm
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    When "Anil" confirms the payout format of "Alpha Growth Fund I" directly
    Then the payout request is refused with "Nothing to confirm"
    And the payout format of "Alpha Growth Fund I" has 1 confirmation audit

  # H9 — Happy path: the only approver confirms their own change, and it is recorded as such
  # E20 — Edge case: an approver without fund update, and a deactivated one, are not counted
  Scenario: Only approver confirms own change
    Given "Ravi" may only view the fund "Alpha Growth Fund I"
    And payout user "Anil" is deactivated
    And "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Meera" opens the Confirm Format popup
    Then the confirm popup says "You are the only approver at Alpha Capital — this is recorded as confirmed by the person who made the change."
    When "Meera" confirms the payout format in the popup
    Then the payout format badge says "Active"
    And the payout format note says "Confirmed by Meera Shah (also made the change) on {today}"

  # E17 — Edge case: a change after confirmation goes back to awaiting
  # E18 — Edge case: the popup shows the old and the new value
  Scenario: Change after confirmation
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And payout user "Meera" is signed in
    When "Meera" changes the payout format field "Entry description" of "Alpha Growth Fund I" to "DIVIDEND"
    Then the payout format badge says "Awaiting confirmation"
    When payout user "Anil" is signed in
    And "Anil" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Anil" opens the Confirm Format popup
    Then the confirm popup says "Entry description: DISTRIB → DIVIDEND"
    And the confirm popup does not say "Bank routing number"

  # E9 — Edge case: saving without changes keeps it active and tells nobody
  Scenario: Save without changes
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And payout user "Meera" is signed in
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Meera" saves the payout format page
    Then the payout format page says "Saved — no changes to confirm."
    And the payout format badge says "Active"
    And "Anil" has 0 emails "Payout file format for Alpha Growth Fund I needs a second approver"

  # E21 — Edge case: the confirmer of one change becomes the maker of the next
  Scenario: Confirmer becomes maker
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And payout user "Anil" is signed in
    When "Anil" changes the payout format field "Entry description" of "Alpha Growth Fund I" to "DIVIDEND"
    And payout user "Meera" is signed in
    And "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Meera" opens the Confirm Format popup
    And "Meera" confirms the payout format in the popup
    Then the payout format badge says "Active"
    And the stored payout format of "Alpha Growth Fund I" was changed by "Anil" and confirmed by "Meera"

  # E22 — Edge case: a retried alert job sends nothing twice
  Scenario: Alert sent once on job retry
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    When the payout alert job runs again for the payout format of "Alpha Growth Fund I"
    Then "Anil" has 1 email "Payout file format for Alpha Growth Fund I needs a second approver"
    And "Anil" has 1 bell "Payout file format for Alpha Growth Fund I needs a second approver"

  # E23 — Edge case: a second change before confirmation alerts again
  Scenario: Two saves, two alerts
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Meera" is signed in
    When "Meera" changes the payout format field "Entry description" of "Alpha Growth Fund I" to "DIVIDEND"
    Then "Anil" has 2 emails "Payout file format for Alpha Growth Fund I needs a second approver"

  # E81 — Edge case: the page stays within its query budget
  Scenario: Format page query budget
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And payout user "Meera" is signed in
    And I count queries by call site
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then at most 12 queries came from "app/packs/funds/payout_files"
