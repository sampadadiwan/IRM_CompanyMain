# Excluded investors in a capital call — security rows (direct requests that bypass the screens).
# Worked examples: openspec/changes/capital-call-excluded-investors/business-rules.md §6; design.md › Security
@funds @security
Feature: Capital call exclusions — access and protected fields

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the Acme exclusions fund
    And a user of another firm
    And a read-only employee of the firm

  # X6 — Error case: another firm's admin can't get the allocation preview of this fund; the owner can (H10)
  @rack_test
  Scenario: Preview refused to another firm
    When outsider requests the allocation preview for "basis=commitment;pct=10;excluded=C;cover=on" directly
    Then the request is refused and shows no figures
    When owner requests the allocation preview for "basis=commitment;pct=10;excluded=C;cover=on" directly
    Then the request returns the allocation

  # X7 — Error case: an employee without create rights on calls can't get the preview
  @rack_test
  Scenario: Preview refused without create rights
    When readonly requests the allocation preview for "basis=commitment;pct=10;excluded=C;cover=on" directly
    Then the request is refused and shows no figures

  # X8 — Error case: another firm's admin can't open the call's Allocation tab; the owner can
  @rack_test
  Scenario: Allocation tab refused to another firm
    When an exclusions call "basis=commitment;pct=10;excluded=C;cover=on" is created
    And outsider requests the call's Allocation tab directly
    Then the request is refused and shows no figures
    When owner requests the call's Allocation tab directly
    Then the request returns the allocation

  # X9 — Error case: cap_at_undrawn and allocation_summary can't be set from a request
  @rack_test
  Scenario: Protected fields are not assignable
    When the owner creates a call "basis=commitment;pct=10;excluded=C;cover=on" directly with "cap_at_undrawn=false;allocation_summary=1"
    Then the direct call is created with the cap on and its own summary

  # X10 — Error case: excluding another firm's commitment through a direct request is refused
  @rack_test
  Scenario: Another firm's commitment can't be excluded
    When the owner creates a call "basis=commitment;pct=10;excluded=Z;cover=on" directly with ""
    Then the direct call is refused with "Excluded investors must be commitments of this fund"
