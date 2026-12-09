@payout_files
Feature: Download a payout file for a distribution
  distribution-payout-files F2 — business-rules.md § 3 (ready or left out), § 6 (batches), § 7 (screens and alerts).
  Q3 2026 Income has the 6 payments P1–P6 of "Shared setup"; Alpha Growth Fund I has the shared NACHA format
  (active once saved — no second approver since 2026-12-09), unless a scenario says otherwise.

  Background:
    Given the Alpha Capital payout setup
    And the distribution "Q3 2026 Income" with its payments

  # H11 — Happy path: three ready, three left out with why and what to do
  # H22 — Happy path: the Actions menu offers Download Payout File
  # E36 — Edge case: an account type mapped "Not ACH" is left out
  # E78 — Edge case: the preview stays within its query budget
  Scenario: Preview lists ready and left-out payments
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the payout clock reads "2026-12-10 10:01"
    And payout user "Meera" is signed in
    When "Meera" opens the distribution's Actions menu for "Q3 2026 Income"
    Then the Actions menu offers "Download Payout File"
    Given I count queries by call site
    When "Meera" clicks Download Payout File in the Actions menu
    Then the preview lists as ready:
      | Meera Shah    | AGF-0012 | 021000021 | ••4421 | Checking | $400,000.00 |
      | Oak Trust LLC | AGF-0031 | 121000358 | ••9910 | Checking | $350,000.00 |
      | R. Iyer       | AGF-0044 | 026009593 | ••1187 | Savings  | $250,000.00 |
    And the preview lists as left out:
      | Blue Pine LP         | $120,000.00 | Bank change awaiting a second approver           |
      | Harbor Family Office | $80,000.00  | Routing number 02100002 is not valid             |
      | Cedar Partners       | $50,000.00  | Account type 'NRO Account' is not set up for ACH |
    And the payout preview says "Will be in this file: 3 payments · $1,000,000.00"
    And the payout preview says "Left out: 3 payments · $250,000.00"
    And the payout preview says "Distribution total: $1,000,000.00 + $250,000.00 = $1,250,000.00"
    And the preview's effective date is "{date 2026-12-11}"
    And the Download File button says "Download File (3 payments)"
    And at most 10 queries came from "app/packs/funds/payout_files"

  # E24 — Edge case: completed comes before every other reason
  # E25 — Edge case: zero net payable
  # E29 — Edge case: account blank
  # E31 — Edge case: account of 3 characters
  # E34 — Edge case: routing blank
  Scenario: Left-out reasons in order
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the Q3 payments are changed:
      | payment | change      | value |
      | P4      | completed   | yes   |
      | P3      | net payable | 0     |
      | P1      | account     |       |
      | P2      | account     | 123   |
      | P6      | routing     |       |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview lists as left out:
      | Meera Shah           | $400,000.00 | Account number missing               |
      | Oak Trust LLC        | $350,000.00 | Account number ending 123 is not valid (3 characters) |
      | R. Iyer              | $0.00       | Nothing to pay                       |
      | Blue Pine LP         | $120,000.00 | Already completed                    |
      | Harbor Family Office | $80,000.00  | Routing number 02100002 is not valid |
      | Cedar Partners       | $50,000.00  | Routing number missing               |
    # X21 — Error case: nothing ready, the button says so
    And the Download File button is disabled saying "Nothing ready to pay"

  # E26 — Edge case: negative net payable
  # E27 — Edge case: sub-cent net payable
  # E28 — Edge case: no KYC
  # E33 — Edge case: account of 18 characters
  Scenario: More left-out reasons
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the Q3 payments are changed:
      | payment | change      | value              |
      | P1      | net payable | 0.004              |
      | P2      | no KYC      |                    |
      | P3      | net payable | -500               |
      | P6      | account     | 123456789012345678 |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview lists as left out:
      | Meera Shah           | $0.00       | Nothing to pay                                    |
      | Oak Trust LLC        | $350,000.00 | No KYC on this folio                              |
      | R. Iyer              | $-500.00    | Nothing to pay                                    |
      | Blue Pine LP         | $120,000.00 | Bank change awaiting a second approver            |
      | Harbor Family Office | $80,000.00  | Routing number 02100002 is not valid              |
      | Cedar Partners       | $50,000.00  | Account number ending 5678 is not valid (18 characters) |

  # E102 — Edge case: a KYC nobody verified is left out, with what to do; the reason comes after a bank change's
  Scenario: Unverified KYC left out
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the Q3 payments are changed:
      | payment | change   | value |
      | P2      | verified | no    |
      | P4      | verified | no    |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview lists as left out:
      | Oak Trust LLC        | $350,000.00 | KYC not verified                         |
      | Blue Pine LP         | $120,000.00 | Bank change awaiting a second approver   |
      | Harbor Family Office | $80,000.00  | Routing number 02100002 is not valid     |
      | Cedar Partners       | $50,000.00  | Account type 'NRO Account' is not set up for ACH |
    And the left-out row of "Oak Trust LLC" says what to do "Open KYC. Check its bank details and click Verify."

  # E30 — Edge case: dashes in the account
  # E32 — Edge case: account of 17 characters
  # E35 — Edge case: spaces in the routing number
  # E37 — Edge case: an account type added after setup
  # E38 — Edge case: exactly the ACH maximum
  Scenario: Values that are cleaned up or at the limits
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the Q3 payments are changed:
      | payment | change       | value             |
      | P1      | account      | 1288-4421         |
      | P2      | account      | 12345678901234567 |
      | P2      | net payable  | 99,999,999.99     |
      | P3      | routing      | 026 009 593       |
      | P6      | account type | Money Market      |
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview lists as ready:
      | Meera Shah    | AGF-0012 | 021000021 | ••4421 | Checking | $400,000.00     |
      | Oak Trust LLC | AGF-0031 | 121000358 | ••4567 | Checking | $99,999,999.99  |
      | R. Iyer       | AGF-0044 | 026009593 | ••1187 | Savings  | $250,000.00     |
    And the preview lists as left out:
      | Blue Pine LP         | $120,000.00 | Bank change awaiting a second approver            |
      | Harbor Family Office | $80,000.00  | Routing number 02100002 is not valid              |
      | Cedar Partners       | $50,000.00  | Account type 'Money Market' is not set up for ACH |

  # E39 — Edge case: over the ACH maximum
  # E40 — Edge case: the default effective date skips the weekend
  Scenario: Amount too large and a Friday preview
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the Q3 payments are changed:
      | payment | change      | value       |
      | P1      | net payable | 120,000,000 |
    And the payout clock reads "2026-12-11 10:00"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview's effective date is "{date 2026-12-14}"
    And the payout preview says "Amount over $99,999,999.99 is too large for one ACH entry"

  # H17 — Happy path: the download records Batch #1 and the tab shows it without a reload
  # H19 — Happy path: the download is a "data exported" security event
  # E82 — Edge case: the popup closes and the tab refreshes
  # H24 — Happy path: the other approvers are alerted, the downloader is not
  # E76 — Edge case: once, even when the job runs again
  # H18 — Happy path: a second preview leaves the held payments out
  Scenario: Download records a batch
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the payout clock reads "2026-12-10 10:01"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" clicks Download File
    Then the downloaded file is named "alpha-growth-fund-i-q3-2026-income-batch-1.ach"
    And the Payout Files tab says "Batch #1 downloaded — 3 payments, $1,000,000.00"
    And the Payout Files tab lists:
      | 1 | Meera Shah | {date 2026-12-10} | NACHA | {date 2026-12-11} | 3 | $1,000,000.00 | Open · 0 of 3 completed |
    And batch 1 of "Q3 2026 Income" holds 3 payments for "$1,000,000.00" by "Meera"
    And the downloaded file is the stored file of batch 1
    And "Meera" has 1 "data.exported" security event for "Batch #1 — Q3 2026 Income"
    And "Anil" has 1 email "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00"
    And "Ravi" has 1 email "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00"
    And "Anil" has 1 bell "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00"
    And "Meera" has 0 emails "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00"
    When the payout alert job runs again for batch 1 of "Q3 2026 Income"
    Then "Anil" has 1 email "Payout file downloaded for Q3 2026 Income — 3 payments, $1,000,000.00"
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview lists as left out:
      | Meera Shah           | $400,000.00 | Already in open Batch #1                         |
      | Oak Trust LLC        | $350,000.00 | Already in open Batch #1                         |
      | R. Iyer              | $250,000.00 | Already in open Batch #1                         |
      | Blue Pine LP         | $120,000.00 | Bank change awaiting a second approver           |
      | Harbor Family Office | $80,000.00  | Routing number 02100002 is not valid             |
      | Cedar Partners       | $50,000.00  | Account type 'NRO Account' is not set up for ACH |
    And the Download File button is disabled saying "Nothing ready to pay"
    And the payout preview says "Payments still in open Batch #1 stay there"

  # E41 — Edge case: today is a valid effective date
  Scenario: Effective date today
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the payout clock reads "2026-12-10 10:01"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" sets the effective date to "{date 2026-12-10}"
    And "Meera" clicks Download File
    Then batch 1 of "Q3 2026 Income" has the effective date "2026-12-10"

  # X23 — Error case: a past effective date records nothing
  Scenario: Past effective date refused
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the payout clock reads "2026-12-10 10:01"
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Meera" sets the effective date to "{date 2026-12-09}"
    And "Meera" clicks Download File and is refused
    Then the page shows the alert "Effective date can't be in the past"
    And "Q3 2026 Income" has 0 payout batches

  # E42 — Edge case: a bank change confirmed after the preview opened goes in the file, and the tab says so
  Scenario: The file has more than the preview showed
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Anil" confirms the bank change of "P4" meanwhile
    And "Meera" clicks Download File
    Then batch 1 of "Q3 2026 Income" holds 4 payments for "$1,120,000.00" by "Meera"
    And the Payout Files tab says "Batch #1 has 4 payments — 1 more than the preview showed"

  # E62 — Edge case: someone else downloaded while the preview was open
  Scenario: Simultaneous downloads
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And "Anil" downloads the payout file of "Q3 2026 Income" directly
    And "Meera" clicks Download File and is refused
    Then the page shows the alert "Batch #1 was just created by Anil Rao — refresh to see what is left"
    And "Q3 2026 Income" has 1 payout batch

  # E63 — Edge case: a double click records one batch
  # X22 — Error case: nothing ready by direct request
  Scenario: Double submit
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    When "Meera" downloads the payout file of "Q3 2026 Income" directly twice
    Then the payout request is refused with "Batch #1 was just created by Meera Shah — refresh to see what is left"
    And "Q3 2026 Income" has 1 payout batch

  # X25 — Error case: the distribution stopped being approved after the preview opened (the format can no longer
  # go back to awaiting since 2026-12-09)
  Scenario: Distribution unapproved between preview and download
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And the distribution "Q3 2026 Income" is unapproved meanwhile
    And "Meera" clicks Download File and is refused
    Then the page shows the alert "Approve the distribution before downloading a payout file"
    And "Q3 2026 Income" has 0 payout batches

  # X26 — Error case: storage fails, nothing is recorded, developers are told
  Scenario: Storage fails
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Meera" is signed in
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    And file storage is failing
    And "Meera" clicks Download File and is refused
    Then the page shows the alert "Couldn't save the payout file — nothing was recorded, try again"
    And "Q3 2026 Income" has 0 payout batches
    And "Meera" has 0 "data.exported" security events for "Batch #1 — Q3 2026 Income"
    And developers were told about the failed payout file

  # H20 — Happy path: Download again returns the stored file, even after the format changed
  # E65 — Edge case: each re-download is recorded
  # E64 — Edge case: a payment deleted after batching still shows in the batch
  # E80 — Edge case: the batch view stays within its query budget
  Scenario: Batch view and download again
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And "Meera" has downloaded the payout file of "Q3 2026 Income"
    And "Meera" saves the entry description "PAYOUT" for the fund "Alpha Growth Fund I"
    And payment "P2" is deleted
    And payout user "Meera" is signed in
    When "Meera" opens the payout distribution "Q3 2026 Income"
    And "Meera" opens the Payout Files tab
    Given I count queries by call site
    When "Meera" views batch 1
    Then at most 8 queries came from "app/packs/funds/payout_files"
    And the batch view lists:
      | Meera Shah    | 021000021 | ••4421 | $400,000.00 | No              |
      | Oak Trust LLC | 121000358 | ••9910 | $350,000.00 | Payment deleted |
      | R. Iyer       | 026009593 | ••1187 | $250,000.00 | No              |
    And the batch view says "alpha-growth-fund-i-q3-2026-income-batch-1.ach"
    When "Meera" clicks Download again
    Then the downloaded file is the stored file of batch 1
    And "Meera" has 2 "data.exported" security events for "Batch #1 — Q3 2026 Income"

  # H23 — Happy path: newest first; a cancelled batch shows why
  # E66 — Edge case: batch numbers run per distribution
  # E79 — Edge case: the tab stays within its query budget
  Scenario: Tab lists batches
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the payout clock reads "2026-12-10 10:01"
    And "Meera" has downloaded the payout file of "Q3 2026 Income"
    And batch 1 of "Q3 2026 Income" was cancelled by "Meera" with "Oak Trust returned R03"
    And "Meera" has downloaded the payout file of "Q3 2026 Income"
    And the distribution "Q4 2026 Return" with its payments
    And "Meera" has downloaded the payout file of "Q4 2026 Return"
    And payout user "Meera" is signed in
    When "Meera" opens the payout distribution "Q3 2026 Income"
    Given I count queries by call site
    When "Meera" opens the Payout Files tab
    Then at most 6 queries came from "app/packs/funds/payout_files"
    And the Payout Files tab lists:
      | 2 | Meera Shah | {date 2026-12-10} | NACHA | {date 2026-12-11} | 3 | $1,000,000.00 | Open · 0 of 3 completed                                    |
      | 1 | Meera Shah | {date 2026-12-10} | NACHA | {date 2026-12-11} | 3 | $1,000,000.00 | Cancelled Oak Trust returned R03 — Meera Shah, {date 2026-12-10} |
    And batch 1 of "Q4 2026 Return" holds 2 payments for "$650,000.00" by "Meera"

  # E68 — Edge case: bulk Mark Payments Completed closes the batch
  # E67 — Edge case: unticking Completed reopens it and holds the payment again
  Scenario: Completing and un-completing payments
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And "Meera" has downloaded the payout file of "Q3 2026 Income"
    And payout user "Meera" is signed in
    When "Meera" marks every payment of "Q3 2026 Income" completed
    And "Meera" opens the Payout Files tab
    Then the Payout Files tab says "Closed · all completed"
    When "Meera" unticks Completed on payment "P1"
    And "Meera" opens the payout distribution "Q3 2026 Income"
    And "Meera" opens the Payout Files tab
    Then the Payout Files tab says "Open · 2 of 3 completed"

  # E71 — Edge case: not approved → greyed with the reason
  Scenario: Unapproved distribution
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And the distribution "Q4 2026 Special" with its payments
    And payout user "Meera" is signed in
    When "Meera" opens the distribution's Actions menu for "Q4 2026 Special"
    Then the Actions menu greys "Download Payout File" with the tooltip "Approve the distribution before downloading a payout file"

  # E72 — Edge case: no format → a link to set it up
  # E74 — Edge case: no format and no batch → no Payout Files tab
  Scenario: Fund without a format
    Given payout user "Meera" is signed in
    When "Meera" opens the distribution's Actions menu for "Q3 2026 Income"
    Then the Actions menu links "Set up this fund's payout file format first" to the payout file format of "Alpha Growth Fund I"
    And the distribution has no Payout Files tab

  # E73 — Edge case (since 2026-12-09): a format just saved is usable at once — the download is offered
  Scenario: Format just saved
    Given "Meera" saved the shared NACHA payout format of "Alpha Growth Fund I"
    And payout user "Meera" is signed in
    When "Meera" opens the distribution's Actions menu for "Q3 2026 Income"
    Then the Actions menu offers "Download Payout File"

  # E90 — Edge case: clicked after the distribution stopped being approved → the reason in a popup, not a silent nothing
  Scenario: Clicked after it stopped being allowed
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And payout user "Meera" is signed in
    When "Meera" opens the distribution's Actions menu for "Q3 2026 Income"
    And the distribution "Q3 2026 Income" is unapproved meanwhile
    And "Meera" clicks Download Payout File in the Actions menu and is refused
    Then the refusal popup says "Approve the distribution before downloading a payout file"

  # India servers: no payout file item, no tab (US only)
  Scenario: Not offered on the India deployment
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format
    And this server is the India deployment
    And payout user "Meera" is signed in
    When "Meera" opens the distribution's Actions menu for "Q3 2026 Income"
    Then the distribution has no Payout Files tab
    And the Actions menu has no Download Payout File item
