# Worked examples: openspec/changes/archive/2026-12-24-kyc-registry-status-filters/design.md#worked-examples (X3, X4, X5)
@kyc @security @registry-status
Feature: CKYC and KRA status on the KYC: other funds and hand edits
  The four registry fields belong to the fund that looked the KYC up, and only a lookup writes them.

  Background:
    Given an entity with a fund and an investor exists
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"

  # X3 — Error case: a posted value for a registry field is ignored (spec: Fields cannot be edited by hand)
  @rack_test
  Scenario: X3 The KYC form cannot set a registry field
    Given the KYC has a KRA lookup "Success" whose record says "Validated" with application number "1234567890"
    When the fund admin posts "Hacked" as the KYC's "kra_status"
    And the fund admin posts "Hacked" as the KYC's "kra_app_no"
    Then the KYC shows "KRA Status" as "Validated"
    And the KYC shows "KRA Number" as "1234567890"

  # X4 — Error case: another fund's admin filters on KRA Status and sees only that fund's KYCs (spec: Other funds are not shown)
  @rack_test
  Scenario: X4 A filter on KRA Status shows only the user's own fund
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA       |
      | Anil  | -    | Validated |
    And another fund "Zeta Capital" has a KYC "Zubin" that KRA says "Validated"
    When the other fund's admin opens the KYC list with a filter on "kra_status" "cont" "Validated"
    Then the KYC list shows the other fund's KYCs and none of the first fund's

  # X5 — Error case: the same through a New KYC shortcut (spec: Other funds are not shown in shortcuts)
  @rack_test
  Scenario: X5 A shortcut lists only the user's own fund
    Given the fund has these KYCs with their CKYC and KRA statuses:
      | name  | CKYC | KRA                       |
      | Anil  | -    | Registered (held by NDML) |
    And another fund "Zeta Capital" has a KYC "Zubin" that KRA says "Registered (held by NDML)"
    When the other fund's admin opens the KYC list with "kra_state" set to "not_done"
    Then the KYC list shows the other fund's KYCs and none of the first fund's
