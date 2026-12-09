@integrations @integration_stubs @security
Feature: Plaid bank feed — who may connect, and whose deposits a run reads
  Only the fund's own company admins can start or finish a bank connection; direct requests from another firm, a
  fund-side user without the admin role, or an investor are refused and nothing reaches Plaid. A feed run reads
  only its own fund's deposits.
  Worked examples: openspec/changes/plaid-bank-feed/business-rules.md § 4

  Background:
    Given Orbit Capital has Alpha Growth Fund I with Call #3 for the bank feed

  # S1 — Security: Other firm's admin
  Scenario: S1 Other firm's admin
    Given Kai is a company admin of Nova Partners with integrations on
    When Kai asks for a Plaid link token for Alpha Growth Fund I directly
    Then the bank feed request was refused
    When Kai posts a bank connection for Alpha Growth Fund I directly
    Then the bank feed request was refused
    And Alpha Growth Fund I has no bank connection
    And nothing was sent to Plaid

  # S2 — Security: Other firm's deposits never cross
  Scenario: S2 Other firm's deposits never cross
    Given Alpha Growth Fund I has a simulated bank feed on "4521"
    And Nova Partners' fund has a kept $250,000 deposit from "SMITH FAMILY TRUST" on 03/12/2026
    And the bank has the "Rivera wire"
    And the bank feed has been read and matched
    And I am logged in as Dana for the bank feed
    When I run reconciliation from the bank feed
    Then the "RIVERA HOLDINGS LLC" row shows "Likely match"
    And there is no "SMITH FAMILY TRUST" row
    And the Trust has 0 payments

  # S3 — Security: Fund-side non-admin direct request
  Scenario: S3 Fund-side non-admin direct request
    Given Sam Lee works on Alpha Growth Fund I without being a company admin
    When Sam posts a bank connection for Alpha Growth Fund I directly
    Then the bank feed request was refused
    And Alpha Growth Fund I has no bank connection
    And nothing was sent to Plaid

  # S4 — Security: Investor direct request
  Scenario: S4 Investor direct request
    Given the Trust contact has a login
    When the Trust contact asks for a Plaid link token for Alpha Growth Fund I directly
    Then the bank feed request was refused
    And nothing was sent to Plaid

  # S6 — Security: Another fund's deposit asked for by id
  Scenario: S6 Another fund's deposit asked for by id
    Given Nova Partners' fund has a kept $250,000 deposit from "SMITH FAMILY TRUST" on 03/12/2026
    When Dana asks for Nova Partners' deposit on Call #3 directly
    Then the deposit was not found
