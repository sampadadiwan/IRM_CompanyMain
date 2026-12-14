@integrations @security
Feature: Xero · fund books for statements-only funds — access and isolation
  A statements connection maps only to the fund's own mapping rules that send entries to an account, and a real
  connection can't be made while CapHive support is signed in as the admin.
  Worked examples: openspec/changes/xero-statements-funds/business-rules.md § 1 (X3–X6)

  Background:
    Given Alpha AIF I is set up for the ledger
    And the entity has integrations switched on
    And the statements rules for Xero are set up
    And I am logged in as Meera for the ledger

  # X3 — Error case: another firm's rule is refused
  @security @integration_stubs @rack_test
  Scenario: X3 Another fund's rule
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And Alpha AIF I has a simulated Xero for its books
    When I post a mapping of "404" to Beta's rule directly
    Then Xero account "404" is Not mapped

  # X4 — Error case: an Excluded rule feeds no statement account, so it can't be a target
  @security @integration_stubs @rack_test
  Scenario: X4 Excluded rule
    Given Alpha AIF I has a simulated Xero for its books
    When I post a mapping of "404" to the rule "Portfolio Allocation · (any name)" directly
    Then Xero account "404" is Not mapped

  # X5 — Error case: another firm's rule as the balancing rule is refused
  @security @integration_stubs @rack_test
  Scenario: X5 Another fund's balancing rule
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And Alpha AIF I has a simulated Xero for its books
    When I post Beta's rule as the balancing rule directly
    Then the mapping answer says "That isn't one of Alpha AIF I's mapping rules"
    And the balancing rule is still not chosen

  # X6 — Error case: support signed in as the admin can't make a real connection
  @security @integration_stubs @rack_test
  Scenario: X6 Support signed in
    When CapHive support signed in as me connects Xero for Alpha AIF I
    Then support is told "Connections can't be made while CapHive support is signed in as you."
