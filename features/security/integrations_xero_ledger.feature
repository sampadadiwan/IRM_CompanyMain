@integrations @security
Feature: Xero · fund books — access and isolation
  Only the firm's own fund accounts can be mapped, and a real connection can't be made while CapHive support is
  signed in as the admin. Worked examples: openspec/changes/xero-fund-ledger-sync/business-rules.md § 1 (X3, X4)

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set
    And the ledger is on
    And the entity has integrations switched on
    And Alpha AIF I has a ledger account "Xero clearing" of type "liability"
    And I am logged in as Meera for the ledger

  # X3 — Error case: another firm's ledger account is refused
  @security @integration_stubs @rack_test
  Scenario: X3 Another fund's account
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And Alpha AIF I has a simulated Xero for its books
    When I post a mapping of "404" to Beta's account directly
    Then Xero account "404" is Not mapped

  # X4 — Error case: support signed in as the admin can't make a real connection
  @security @integration_stubs @rack_test
  Scenario: X4 Support signed in
    When CapHive support signed in as me connects Xero for Alpha AIF I
    Then support is told "Connections can't be made while CapHive support is signed in as you."
