# F6 — Payout files: refusals and smuggled values (distribution-payout-files).
# Worked examples: openspec/changes/distribution-payout-files/business-rules.md (Shared setup there).
@payout_files
Feature: Payout files — access refusals
  Only users who may change a fund set up its payout file format, and a save can never mark itself confirmed.

  Background:
    Given the Alpha Capital payout setup

  # X20 — Error case: status and confirmer smuggled into a save are ignored; the change still awaits a second approver
  Scenario: Status smuggled in a save
    When "Meera" sends the shared NACHA payout format of "Alpha Growth Fund I" directly with status "active" and confirmed by "Anil"
    Then the payout format of "Alpha Growth Fund I" is still awaiting confirmation with no confirmation audit
    And the stored payout format of "Alpha Growth Fund I" was changed by "Meera" and confirmed by nobody

  # X32 — Error case: a view-only user is refused the page and the save
  Scenario: View-only user refused
    Given payout user "Vikram" is signed in
    When "Vikram" opens the payout file format page of "Alpha Growth Fund I" by its address
    Then the payout page is refused with "Access Denied"
    When "Vikram" sends a payout format change for "Alpha Growth Fund I" directly with "kind" set to "nacha"
    Then the payout request is refused
    And "Alpha Growth Fund I" has no stored payout format

  # X30 — Error case: an investor contact gets none of the payout file screens or files
  Scenario: Investor refused
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the distribution "Q3 2026 Income" with its payments
    And "Meera" has downloaded the payout file of "Q3 2026 Income"
    And "Lena" is an investor contact of payment "P1"
    When "Lena" requests the preview of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    When "Lena" requests the download of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    When "Lena" requests the tab of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    When "Lena" requests the batch-file of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    And "Q3 2026 Income" has 1 payout batch

  # X31 — Error case: another firm's user gets nothing of Alpha Capital's
  Scenario: Other firm refused
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the distribution "Q3 2026 Income" with its payments
    And "Meera" has downloaded the payout file of "Q3 2026 Income"
    When "Omar" requests the batch-file of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    When "Omar" requests the batch of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    When "Omar" requests the download of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    When "Omar" confirms the payout format of "Alpha Growth Fund I" directly
    Then the payout request is refused or not found
    And "Q3 2026 Income" has 1 payout batch

  # X33 — Error case: a crafted download of an unapproved distribution is refused with the reason
  Scenario: Direct download of an unapproved distribution
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the distribution "Q4 2026 Special" with its payments
    When "Meera" requests the download of "Q4 2026 Special" directly
    Then the payout request is refused with "Approve the distribution before downloading a payout file"
    And "Q4 2026 Special" has 0 payout batches

  # X34 — Error case: a crafted preview without a format is refused with the reason
  Scenario: Direct preview without a format
    Given the distribution "Q3 2026 Income" with its payments
    When "Meera" requests the preview of "Q3 2026 Income" directly
    Then the payout request is refused with "Set up this fund's payout file format first"

  # E77 — Edge case: support signed in as Meera downloads; the batch is Meera's, the event names the support user
  Scenario: Support signed in as a fund admin
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the distribution "Q3 2026 Income" with its payments
    When a support user signed in as "Meera" downloads the payout file of "Q3 2026 Income"
    Then batch 1 of "Q3 2026 Income" holds 3 payments for "$1,000,000.00" by "Meera"
    And the security event for "Batch #1 — Q3 2026 Income" names the support user

  # X36 — Error case: access removed between the Mark Completed click and the job: nothing completed, the user told
  Scenario: Access lost before the completion job ran
    Given the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the distribution "Q3 2026 Income" with its payments
    And "Anil" has downloaded the payout file of "Q3 2026 Income"
    And "Anil" loses access to the fund "Alpha Growth Fund I"
    When the completion job runs for batch 1 of "Q3 2026 Income" with "P1, P3" for "Anil"
    Then payment "P1" is not completed
    And payment "P3" is not completed
    And "Anil" got the payout message "Couldn't mark payments completed: you no longer have access to Q3 2026 Income"
