@integrations
Feature: Xero · fund books — the mode is fixed per connection
  A connection made while the fund's ledger is off books Xero as account entries (statements mode); one made with
  the ledger on books journals (ledger mode). Switching the ledger on later stops a statements connection until
  Xero is disconnected and connected again from ⚙ Setup; a reconnect keeps the mode.
  Worked examples: openspec/changes/xero-statements-funds/business-rules.md § 4

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set
    And the entity has integrations switched on
    And the statements rules for Xero are set up
    And I am logged in as Meera for the ledger

  # E12 — Edge case: the ledger is switched on after a statements connection — nothing moves, and it says why
  @integration_stubs @rack_test
  Scenario: E12 Ledger switched on later
    Given Alpha AIF I has a simulated Xero for its books
    And the standard statements mapping
    And the ledger is on
    When the Xero sync runs
    Then the newest Xero sync is "Failed" with detail containing "Alpha AIF I's ledger is on now, and this connection brings Xero in as account entries"
    And last month has no Xero entries
    And the Mapping tab warns that the ledger is on
    And the Xero card on Setup warns that the connection must be made again

  # E13 — Edge case: a reconnect keeps statements mode; disconnecting and connecting again makes a ledger connection
  @integration_stubs @rack_test
  Scenario: E13 Reconnect keeps the mode; connect again changes it
    Given Alpha AIF I has a simulated Xero for its books
    And the ledger is on
    When Meera reconnects the Xero
    Then the Xero connection is in statements mode
    When Meera disconnects the Xero
    And I connect a simulated Xero from Setup
    Then the Xero connection is in ledger mode
    And the Mapping tab offers ledger accounts

  # E14 — Edge case: a ledger connection whose ledger is switched off says so on the Statements tab and syncs nothing
  @integration_stubs @rack_test
  Scenario: E14 Ledger connection, ledger off later
    Given the ledger is on
    And I connect a simulated Xero from Setup
    And the ledger is switched off
    Then the Statements card says "Ledger mode"
    And a Xero sync reads no month
