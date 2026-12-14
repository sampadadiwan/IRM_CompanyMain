# F1 — Payout file format: NACHA setup (phase 1). A saved format is active at once: the second-person
# confirmation (H7, H9, E18–E23, X17–X19, X38) was removed by user decision 2026-12-09.
# Worked examples: openspec/changes/distribution-payout-files/business-rules.md §1–§2 (Shared setup there).
# Dates on screen are "today" in the active locale's format; the business rules show them as Dec 10, 2026.
@payout_files
Feature: Payout file format — NACHA settings
  A fund's admin sets up the NACHA file its bank accepts; payout files use it as soon as it is saved.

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
    # kyc-aba-routing-number E1 — Edge case: a new NACHA format reads the KYC's own ABA column by default
    And the routing number field has "ABA Routing Number (KYC)" selected

  # H2 — Happy path: valid NACHA settings are saved and active at once, with who changed them
  # E2 — Edge case: a routing number typed with spaces is stored without them
  # H8 — Happy path (since 2026-12-09): no approver is asked to confirm, so nobody is alerted
  Scenario: Valid NACHA settings saved
    Given payout user "Meera" is signed in
    When "Meera" saves the NACHA payout format of "Alpha Growth Fund I" with:
      | Bank routing number  | 021 000 021          |
      | Bank name            | FIRST BANK OF AUSTIN |
      | Company ID           | 1234567890           |
      | Company name         | ALPHA GROWTH I       |
      | Entry description    | DISTRIB              |
      | Routing number field | ABA Routing Number   |
    Then the payout format page says "Payout file format saved."
    And the payout format badge says "Active"
    And the payout format note says "Changed by Meera Shah on {today}"
    And the stored payout format of "Alpha Growth Fund I" has the bank routing number "021000021"
    And the stored payout format of "Alpha Growth Fund I" is active
    And "Anil" has 0 emails "Payout file format for Alpha Growth Fund I needs a second approver"
    And "Anil" has 0 bells "Payout file format for Alpha Growth Fund I needs a second approver"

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
    Then the payout format badge says "Active"
    And the stored payout format of "Alpha Growth Fund I" has the company name "ALPHA GROWTH FND"

  # H4 — Happy path: the balancing debit keeps the fund's account encrypted; the page shows its last 4 only
  # and the audit shows it filtered
  Scenario: Balancing debit saved
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Meera" is signed in
    When "Meera" turns on the balancing debit of "Alpha Growth Fund I" with the fund account "88004400"
    Then the payout format badge says "Active"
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
      | Alpha Growth Fund I | routing_source                   | field:notes | Routing number field must be the ABA routing number, the IFSC/SWIFT box or a bank-code payout field |
      | Alpha Growth Fund I | routing_source                   | field:iban  | Routing number field must be the ABA routing number, the IFSC/SWIFT box or a bank-code payout field |
      | Alpha Growth Fund I | account_type_map.Savings Account | wire        | Account type map: wire is not Checking, Savings or Not ACH                  |

  # E17 — Edge case: a later change is active at once and names who made it
  Scenario: Change to an active format
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Anil" is signed in
    When "Anil" changes the payout format field "Entry description" of "Alpha Growth Fund I" to "DIVIDEND"
    Then the payout format page says "Payout file format saved."
    And the payout format badge says "Active"
    And the payout format note says "Changed by Anil Rao on {today}"
    And the stored payout format of "Alpha Growth Fund I" was changed by "Anil" and confirmed by nobody

  # E9 — Edge case: saving without changes keeps it active and the last change's author
  Scenario: Save without changes
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Anil" is signed in
    When "Anil" opens the payout file format of the fund "Alpha Growth Fund I"
    And "Anil" saves the payout format page
    Then the payout format page says "Payout file format saved."
    And the payout format badge says "Active"
    And the payout format note says "Changed by Meera Shah on {today}"

  # E81 — Edge case: the page stays within its query budget
  Scenario: Format page query budget
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Meera" is signed in
    And I count queries by call site
    When "Meera" opens the payout file format of the fund "Alpha Growth Fund I"
    Then at most 12 queries came from "app/packs/funds/payout_files"
