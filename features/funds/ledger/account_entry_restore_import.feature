@import @account_entry_restore_import @funds
Feature: Restoring account entries through the account entries import
  A sheet downloaded from account entries can carry each entry's original Id, its Fund Formula Id,
  Allocation Run Id, Explanation and Tracking Amount. The import uses them when present, so entries an
  allocation run deleted can be put back exactly as they were. A sheet without these columns imports
  exactly as before.

  Background:
    Given there is a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund;currency=INR"
    Given the user has role "company_admin"
    Given there is a fund "name=Master Fund;currency=INR;unit_types=A1" for the entity
    And the fund has folios "101,102"
    And there is an enabled fund formula "Setup Fee"
    And there is a finished allocation run "start_date=2024-01-01;end_date=2024-03-31"
    And there is a portfolio investment record for the fund

  Scenario: A restore sheet puts every kind of entry back exactly as it was
    When I import this account entries restore sheet
      | Id      | Folio No | Reporting Date | Entry Type           | Name       | Amount (Folio Currency) | Amount (Fund Currency) | Tracking Amount | Cumulative | Rule For   | Notes      | Parent Type         | Parent Id              | Ref Id | Fund Formula Id     | Allocation Run Id | Explanation                     | Expense Head |
      | 9100001 | 101      | 2024-03-31     | Fee                  | Setup Fee  | 100.12345678            | 100.12345678           | 1.23            | false      | accounting |            |                     |                        | 0      | {formula:Setup Fee} | {run}             | ["fee = 0.1 * 1001.2345678"]    |              |
      | 9100002 | 102      | 2024-03-31     | Fee                  | Setup Fee  | 300.5                   | 300.5                  | 3.01            | true       | accounting |            |                     |                        | 0      | {formula:Setup Fee} | {run}             |                                 |              |
      | 9100003 |          | 2024-03-31     | Fee                  | Fund Fee   | 0                       | 400.62345678           | 4.01            | false      | reporting  |            | Investor            | {investor:101}         | 0      | {formula:Setup Fee} | {run}             | ["total = 400.62345678", "ok"]  |              |
      | 9100004 | 101      | 2024-03-31     | Fee                  | Fee Share  | 10                      | 10                     | 0               | false      | accounting |            | AccountEntry        | 9100001                | 0      | {formula:Setup Fee} | {run}             |                                 |              |
      | 9100005 | 102      | 2024-03-31     | Portfolio Allocation | PI Share   | 20                      | 20                     | 0               | false      | accounting |            | PortfolioInvestment | {portfolio investment} | 0      | {formula:Setup Fee} | {run}             |                                 |              |
      | 9100006 | 101      | 2024-03-31     | Expense              | Legal Fee  | 50                      | 50                     | 0               | false      | accounting | Paid in Q1 |                     |                        | 7      | {formula:Setup Fee} | {run}             |                                 | Legal        |
      |         | 102      | 2024-03-31     | Expense              | Manual Fee | 25                      | 25                     |                 | false      | accounting |            |                     |                        | 0      |                     |                   |                                 |              |
    Then the import should have "7" rows processed and "0" failed
    And the restored account entries should match the sheet exactly
    And the account entry "Manual Fee" should have a new id and no formula, run, explanation or tracking amount
    And account entries should have the custom field "expense_head" and none for the restore columns

  Scenario: A sheet without the restore columns imports as before
    When I import this account entries restore sheet
      | Folio No | Reporting Date | Entry Type | Name      | Amount (Folio Currency) | Amount (Fund Currency) | Cumulative | Rule For   |
      | 101      | 2024-03-31     | Expense    | Plain Fee | 25                      | 25                     | false      | accounting |
    Then the import should have "1" rows processed and "0" failed
    And the account entry "Plain Fee" should have a new id and no formula, run, explanation or tracking amount
    And account entries should have no custom fields for the restore columns

  Scenario: Rows whose id, formula, run or explanation don't fit are refused and the rest go in
    Given the fund already has an account entry with id "9100101"
    And there is another fund "Other Fund" with a formula "Other Fund Formula" and a finished allocation run
    When I import this account entries restore sheet
      | Id      | Folio No | Reporting Date | Entry Type | Name    | Amount (Folio Currency) | Amount (Fund Currency) | Cumulative | Rule For   | Fund Formula Id              | Allocation Run Id | Explanation |
      | 9100101 | 101      | 2024-03-31     | Fee        | Fee One | 1                       | 1                      | false      | accounting | {formula:Setup Fee}          | {run}             |             |
      | 9100102 | 101      | 2024-03-31     | Fee        | Fee Two | 2                       | 2                      | false      | accounting | {formula:Other Fund Formula} | {run}             |             |
      | 9100103 | 101      | 2024-03-31     | Fee        | Fee Six | 3                       | 3                      | false      | accounting | {formula:Setup Fee}          | {other run}       |             |
      | 9100104 | 101      | 2024-03-31     | Fee        | Fee Ten | 4                       | 4                      | false      | accounting | {formula:Setup Fee}          | {run}             | not json    |
      | 9100105 | 101      | 2024-03-31     | Fee        | Fee Ok  | 5                       | 5                      | false      | accounting | {formula:Setup Fee}          | {run}             |             |
    Then the import should have "1" rows processed and "4" failed
    And the import row errors should be
      | row | message                                                                    |
      | 2   | Error Account entry 9100101 already exists                                 |
      | 3   | Error Fund formula {formula:Other Fund Formula} not found in fund Master Fund |
      | 4   | Error Allocation run {other run} not found in fund Master Fund             |
      | 5   | Error Explanation is not valid JSON                                        |
    And there should be no account entries with ids "9100102,9100103,9100104"
    And the account entry with id "9100105" should have formula "Setup Fee" and the allocation run

  Scenario: The account entries upload page has no browser preview
    Given I am logged in
    When I open the upload page for "AccountEntry" imports into the fund
    Then I should see that the upload has no preview
    When I open the upload page for "CapitalCommitment" imports into the fund
    Then I should see the upload preview
