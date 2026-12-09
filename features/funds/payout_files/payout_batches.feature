@payout_files
Feature: Cancel a payout batch and mark its payments completed
  distribution-payout-files F5 — business-rules.md § 6 (cancel), § 7 (E75), § 8 (mark completed).
  Batch #1 of Q3 2026 Income is Meera's download of the shared NACHA format: Meera Shah, Oak Trust LLC and R. Iyer
  (P1–P3), effective 11/12/2026.

  Background:
    Given the Alpha Capital payout setup
    And the distribution "Q3 2026 Income" with its payments
    And the fund "Alpha Growth Fund I" has the shared NACHA payout format confirmed by "Anil"
    And the payout clock reads "2026-12-10 10:01"
    And "Meera" has downloaded the payout file of "Q3 2026 Income"

  # ── cancel ──────────────────────────────────────────────────────────────────

  # H21 — Happy path: cancelling frees the unpaid payment for a new file; completed ones stay completed
  # E70 — Edge case: a cancelled batch still downloads its original file
  # E75 — Edge case: investors hear nothing of the format, the download or the cancel
  Scenario: Cancel frees unpaid payments
    Given "Lena" is an investor contact of payment "P2"
    And "Meera" saves the entry description "DIVIDEND" for the fund "Alpha Growth Fund I" and "Anil" confirms it
    And the Q3 payments are changed:
      | payment | change    | value |
      | P1      | completed | yes   |
      | P3      | completed | yes   |
    And payout user "Meera" is signed in
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens the Cancel Batch popup
    Then the Cancel Batch popup says "1 unpaid payment can go in a new file"
    And the Cancel Batch popup says "Oak Trust LLC. Completed payments stay completed."
    When "Meera" closes the popup
    And "Meera" cancels the batch with the reason "Oak Trust returned R03"
    Then the batch status says "Cancelled"
    And the batch view says "Oak Trust returned R03 — Meera Shah"
    And the batch has no "Cancel Batch" button
    And the batch has no "Mark Completed" button
    When "Meera" clicks Download again
    Then the downloaded file is the stored file of batch 1
    When "Meera" opens Download Payout File for "Q3 2026 Income"
    Then the preview lists as ready:
      | Oak Trust LLC | AGF-0031 | 121000358 | ••9910 | Checking | $350,000.00 |
    And "Lena" received no email and no bell

  # X27 — Error case: a reason under 10 characters is refused and the batch stays open
  # E69 — Edge case: exactly 10 characters is enough
  Scenario: Reason too short
    Given payout user "Meera" is signed in
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" tries to cancel the batch with the reason "returned"
    Then the cancel error says "Reason is too short (minimum is 10 characters)"
    When "Meera" closes the popup
    Then the batch status says "Open · 0 of 3 completed"
    When "Meera" cancels the batch with the reason "Bank error"
    Then the batch status says "Cancelled"

  # X28 — Error case: a closed batch (every payment completed) can't be cancelled
  # H26 — Happy path: all completed closes the batch
  Scenario: Closed batch
    Given payout user "Meera" is signed in
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    And "Meera" confirms Mark Completed
    Then the batch status says "Closed · all completed"
    And the batch has no "Cancel Batch" button
    And the batch has no "Mark Completed" button
    When "Meera" sends cancel for batch 1 of "Q3 2026 Income" directly
    Then the payout request is refused with status 422 and "Batch #1 can no longer be cancelled"
    And batch 1 of "Q3 2026 Income" is not cancelled

  # X29 — Error case: a cancelled batch can't be cancelled again; its reason stays
  # X35 — Error case: a cancelled batch can't be marked completed
  Scenario: Cancelled batch
    Given batch 1 of "Q3 2026 Income" was cancelled by "Meera" with "Oak Trust returned R03"
    When "Meera" sends cancel for batch 1 of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    And batch 1 of "Q3 2026 Income" has the cancel reason "Oak Trust returned R03"
    When "Meera" sends complete for batch 1 of "Q3 2026 Income" directly
    Then the payout request is refused or not found
    And payment "P1" is not completed

  # ── mark completed ──────────────────────────────────────────────────────────

  # H25 — Happy path: mark two of three, with the effective date as the payment date
  # E83 — Edge case: investors are not emailed by completing, as when a payment is ticked by hand
  # E85 — Edge case: a payment date typed earlier is overwritten with the effective date
  # E86 — Edge case: the distribution's journey is moved on
  # E97 — Edge case: while the job runs the batch offers no actions; a refresh shows them with the new counts
  # E98 — Edge case: the form sends only the unticked payments, so a batch of thousands stays under the request limit
  Scenario: Mark two of three
    Given "Lena" is an investor contact of payment "P1"
    And payment "P3" has the payment date "2026-12-01"
    And payout user "Meera" is signed in
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    Then the Mark Completed button says "Mark Completed (3)"
    When "Meera" unticks "Oak Trust LLC" in the popup
    Then the Mark Completed button says "Mark Completed (2)"
    And the Mark Completed popup says "2 payments marked completed"
    And the Mark Completed popup says "Oak Trust LLC stays in this batch"
    And the Mark Completed form sends only "Oak Trust LLC" as left out
    When "Meera" confirms Mark Completed
    Then the batch has no "Mark Completed" button
    And the batch has no "Cancel Batch" button
    And payment "P1" is completed on "2026-12-11"
    And payment "P3" is completed on "2026-12-11"
    And payment "P2" is not completed
    When "Meera" opens batch 1 of "Q3 2026 Income"
    Then the batch status says "Open · 2 of 3 completed"
    And the batch has a "Mark Completed" button
    And "Meera" got the payout message "2 of 2 payments marked completed for Batch #1"
    And the journey of "Q3 2026 Income" was re-checked
    And "Lena" received no email and no bell

  # E84 — Edge case: a payment completed by hand after the popup opened keeps its date and is not sent to the job
  # E87 — Edge case: the job running again completes nothing twice
  Scenario: Already completed payments skipped
    Given payout user "Meera" is signed in
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    And "Meera" unticks "Oak Trust LLC" in the popup
    Given payment "P1" is completed by hand on "2026-12-05" meanwhile
    When "Meera" confirms Mark Completed
    Then payment "P1" is completed on "2026-12-05"
    And payment "P3" is completed on "2026-12-11"
    And "Meera" got the payout message "1 of 1 payments marked completed for Batch #1"
    When the completion job runs for batch 1 of "Q3 2026 Income" with "P1, P3" for "Meera"
    Then no payment was updated by that run
    And "Meera" got the payout message "0 of 2 payments marked completed for Batch #1 (2 were already completed)"

  # E93 — Edge case: with nothing ticked Mark Completed can't be clicked
  Scenario: Nothing ticked
    Given payout user "Meera" is signed in
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    And "Meera" unticks "Meera Shah" in the popup
    And "Meera" unticks "Oak Trust LLC" in the popup
    And "Meera" unticks "R. Iyer" in the popup
    Then the Mark Completed button says "Mark Completed (0)"
    And the Mark Completed button can't be clicked
    When "Meera" sends complete-hash for batch 1 of "Q3 2026 Income" directly
    Then the payout request is refused with status 422 and "Tick at least one payment"

  # E94 — Edge case: a cancel landing while the job runs stops it; the payments after it stay unpaid
  Scenario: Cancelled while completing
    Given payout user "Meera" is signed in
    And "Anil" cancels batch 1 of "Q3 2026 Income" while the completion job runs
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    And "Meera" confirms Mark Completed
    Then payment "P1" is completed on "2026-12-11"
    And payment "P2" is not completed
    And payment "P3" is not completed
    And "Meera" got the payout message "1 of 3 payments marked completed for Batch #1. Stopped: Batch #1 was cancelled meanwhile"

  # E95 — Edge case: a payment another run completed first is skipped, keeping that run's date
  Scenario: Another run got there first
    Given payout user "Meera" is signed in
    And another run completes payment "P3" on "2026-12-05" while the completion job runs
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    And "Meera" unticks "Oak Trust LLC" in the popup
    And "Meera" confirms Mark Completed
    Then payment "P1" is completed on "2026-12-11"
    And payment "P3" is completed on "2026-12-05"
    And "Meera" got the payout message "1 of 2 payments marked completed for Batch #1 (1 was already completed)"

  # E96 — Edge case: a payment deleted after the click is named in the message
  Scenario: Payment deleted before the job ran
    Given payment "P3" is deleted
    When the completion job runs for batch 1 of "Q3 2026 Income" with "P1, P3" for "Meera"
    Then payment "P1" is completed on "2026-12-11"
    And "Meera" got the payout message "1 of 2 payments marked completed for Batch #1. Not completed: R. Iyer (deleted)"

  # E99 — Edge case: a cancel refused because the batch closed meanwhile also redraws the card without its buttons
  Scenario: Batch closed while the cancel popup was open
    Given payout user "Meera" is signed in
    When "Meera" opens batch 1 of "Q3 2026 Income"
    Given every payment of "Q3 2026 Income" is completed by hand meanwhile
    When "Meera" tries to cancel the batch with the reason "Oak Trust returned R03"
    Then the cancel error says "Batch #1 can no longer be cancelled"
    When "Meera" closes the popup
    Then the batch status says "Closed · all completed"
    And the batch has no "Cancel Batch" button

  # E100 — Edge case: one payment's error is named; the others are still completed and the user is still told
  Scenario: One payment fails to complete
    Given payout user "Meera" is signed in
    And completing the first payment raises an error
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    And "Meera" unticks "Oak Trust LLC" in the popup
    And "Meera" confirms Mark Completed
    Then payment "P1" is not completed
    And payment "P3" is completed on "2026-12-11"
    And "Meera" got the payout message "1 of 2 payments marked completed for Batch #1. Not completed: Meera Shah (couldn't be saved)"

  # E101 — Edge case: a net payable recomputed away from what the file paid is named in the message
  Scenario: Net payable changed since the file
    Given payout user "Meera" is signed in
    And completing the first payment recomputes its net payable 150 dollars lower
    When "Meera" opens batch 1 of "Q3 2026 Income"
    And "Meera" opens Mark Completed
    And "Meera" unticks "Oak Trust LLC" in the popup
    And "Meera" confirms Mark Completed
    Then payment "P1" is completed on "2026-12-11"
    And "Meera" got the payout message "2 of 2 payments marked completed for Batch #1. Net payable changed since the file: Meera Shah ($400,000.00 in the file, now $399,850.00)"
