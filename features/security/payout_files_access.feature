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
