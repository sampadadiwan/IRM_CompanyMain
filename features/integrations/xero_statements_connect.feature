@integrations
Feature: Xero · fund books for statements-only funds — connecting and mapping
  A fund that keeps financial statements without the ledger connects Xero from Financial statements › Statements,
  in statements mode, and maps each Xero account to one of its mapping rules with a direction (From Xero / To Xero).
  Worked examples: openspec/changes/xero-statements-funds/business-rules.md § 1

  Background:
    Given Alpha AIF I is set up for the ledger
    And the entity has integrations switched on
    And the statements rules for Xero are set up
    And I am logged in as Meera for the ledger

  # H1 — Happy path: connect from the Statements tab; the connection is in statements mode
  @integration_stubs @rack_test
  Scenario: H1 Connect from Statements
    Then the Statements tab shows the Xero card in "statements mode"
    When I connect a simulated Xero from the Statements tab
    Then Alpha AIF I has a Xero connection "Xero · Alpha AIF I (simulated)" owned by the fund
    And the Xero connection is in statements mode
    When the Xero sync runs
    Then the Mapping tab says "Statements mode" and lists 6 Xero accounts Not mapped
    And the Statements card says "Statements mode"

  # H2 — Happy path: map to rules with directions; balancing rule and Xero clearing account
  @integration_stubs @rack_test
  Scenario: H2 Map to rules
    Given Alpha AIF I has a simulated Xero for its books
    When I choose the balancing rule "Xero · Clearing (Xero clearing)" and Xero "899 CapHive clearing" on the Mapping tab
    And I set Xero account "404" to "From Xero → Non Deal Expense · Audit Fees (Professional fees)" on the Mapping tab
    And I set Xero account "270" to "From Xero → Interest · (any name) (Interest income)" on the Mapping tab
    And I set Xero account "300" to "To Xero → Capital · Contributions (Unit capital contributed)" on the Mapping tab
    Then the balancing rule is saved as "Xero · Clearing" and Xero "899"
    And Xero account "404" is mapped "From Xero" to the rule "Non Deal Expense · Audit Fees"
    And Xero account "270" is mapped "From Xero" to the rule "Interest · (any name)"
    And Xero account "300" is mapped "To Xero" to the rule "Capital · Contributions"

  # H3 — Happy path: copy another statements fund's mapping; rules paired by entry type and name; never from a
  # ledger-mode connection
  @integration_stubs @rack_test
  Scenario: H3 Copy another fund's mapping
    Given Alpha AIF I has a simulated Xero for its books
    And the standard statements mapping
    And Alpha AIF II keeps statements without the ledger with the rule "Non Deal Expense · Audit Fees" and a simulated Xero
    And Alpha AIF III keeps its ledger on with a simulated Xero
    When I copy the mapping of Alpha AIF I on Alpha AIF II's Mapping tab, statements
    Then I should see "1 account copied from Xero · Alpha AIF I (simulated)"
    And I should see "Not copied (no matching mapping rule here): 270 Interest income"
    And Alpha AIF II's Xero account "404" is mapped "From Xero" to its rule "Non Deal Expense · Audit Fees"
    And the copy list doesn't offer Alpha AIF III's ledger connection

  # E1 — Edge case: neither the ledger nor financial statements — nothing to connect to
  @integration_stubs @rack_test
  Scenario: E1 Neither ledger nor statements
    Given Alpha AIF I has no financial statements settings
    Then there is no Xero card on the Statements tab
    When I post a simulated Xero connect for Alpha AIF I directly
    Then the request is refused and no Xero connection is made

  # E2 — Edge case: a fund with its ledger on connects in ledger mode, from ⚙ Setup
  @integration_stubs @rack_test
  Scenario: E2 Ledger fund unchanged
    Given the ledger system accounts are set
    And the ledger is on
    Then there is no Xero card on the Statements tab
    When I connect a simulated Xero from Setup
    Then the Xero connection is in ledger mode

  # X1 — Error case: one rule can't go both ways on a connection
  @integration_stubs @rack_test
  Scenario: X1 Same rule both ways
    Given Alpha AIF I has a simulated Xero for its books
    And the standard statements mapping
    When I set Xero account "090" to "To Xero → Non Deal Expense · Audit Fees (Professional fees)" on the Mapping tab
    Then the mapping answer says "Non Deal Expense · Audit Fees already receives from Xero on this connection"
    And Xero account "090" is Not mapped

  # X2 — Error case: the balancing rule can't be mapped
  @integration_stubs @rack_test
  Scenario: X2 Balancing rule mapped
    Given Alpha AIF I has a simulated Xero for its books
    And the balancing rule is "Xero · Clearing" and Xero "899"
    When I set Xero account "404" to "From Xero → Xero · Clearing (Xero clearing)" on the Mapping tab
    Then the mapping answer says "That rule is the balancing rule; it can't be mapped"
    And Xero account "404" is Not mapped
