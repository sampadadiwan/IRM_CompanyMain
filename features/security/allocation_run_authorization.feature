@funds @security
Feature: Allocation runs — Allocate, Lock and Unlock are refused to users who can't edit the fund
  Starting an allocation, locking a run and unlocking a run all need the right to edit the fund
  (FundPolicy#allocate?, AllocationRunPolicy#lock? / #unlock?). A read-only employee of the firm can open the
  fund but not its Allocate screen, and another firm's admin can't touch the fund at all — not from the screen,
  and not by sending the request from their own browser. Coverage review 2026-12-08 (allocation runs), gap C36.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is a fund "name=Guarded Fund;currency=INR;unit_types=A" for the entity
    And the allocation authorization fund has an open run and a locked run
    And the allocation authorization firm has a read-only employee of the fund
    And another firm has an admin for the allocation authorization checks

  # ALLOC-COV-3 — happy pair: the fund's admin sees Submit, Lock and Unlock, and the same browser-sent Lock and
  #   Unlock requests used below do work for them (so the refusals below are the policy, not the mechanism)
  @allocation_run_authorization
  Scenario: ALLOC-COV-3 The fund's admin can lock and unlock runs from the Allocate screen's requests
    When "the fund's admin" signs in for the allocation authorization checks
    And they open the fund's Allocate screen
    Then the Allocate screen shows Submit, Lock and Unlock
    When they send Lock for the open run from their browser
    Then the open run is now locked
    When they send Unlock for the locked run from their browser
    Then the locked run is now unlocked

  # ALLOC-COV-4 — a read-only employee opens the fund but is refused the Allocate screen, Lock, Unlock and Allocate
  @allocation_run_authorization
  Scenario: ALLOC-COV-4 A read-only employee can't allocate, lock or unlock
    When "the read-only employee" signs in for the allocation authorization checks
    And they open the fund's page
    Then they see the fund's name on its page
    When they open the fund's Allocate screen
    Then the allocation request is refused with Access Denied
    And the Allocate screen's Submit, Lock and Unlock are not shown
    When they send Lock for the open run from their browser
    Then the allocation request is refused with Access Denied
    And the open run is still unlocked
    When they send Unlock for the locked run from their browser
    Then the allocation request is refused with Access Denied
    And the locked run is still locked
    When they send Allocate for "01/07/2024" to "30/09/2024" from their browser
    Then the allocation request is refused with Access Denied
    And no allocation run was started on the fund

  # ALLOC-COV-5 — another firm's admin is refused the Allocate screen, Lock, Unlock and Allocate on this fund
  @allocation_run_authorization
  Scenario: ALLOC-COV-5 Another firm's admin can't allocate, lock or unlock
    When "the other firm's admin" signs in for the allocation authorization checks
    And they open the fund's Allocate screen
    Then the allocation request is refused with Access Denied
    And the Allocate screen's Submit, Lock and Unlock are not shown
    When they send Lock for the open run from their browser
    Then the allocation request is refused with Access Denied
    And the open run is still unlocked
    When they send Unlock for the locked run from their browser
    Then the allocation request is refused with Access Denied
    And the locked run is still locked
    When they send Allocate for "01/07/2024" to "30/09/2024" from their browser
    Then the allocation request is refused with Access Denied
    And no allocation run was started on the fund
