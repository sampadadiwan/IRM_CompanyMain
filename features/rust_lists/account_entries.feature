# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# Not here: which fund the list opens on in every case (features/funds/ledger/account_entries_default_fund.feature, account_entries_fund_required.feature).
# The search box is not tested: the app keeps no search index of account entries.
@core
Feature: Account entries list
  One fund's ledger, for this year: the first fund the user may see, or the one picked in the filter.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And these funds and folios for the money lists:
      | firm            | fund         | folio | stakeholder | committed |
      | my firm         | Growth Fund  | GR1   | Meera Shah  | 3000000   |
      | my firm         | Growth Fund  | GR2   | Ravi Menon  | 1000000   |
      | my firm         | Growth Fund  | GR3   | Acme Office | 2000000   |
      | my firm         | Income Fund  | IN1   | Nila Rao    | 4000000   |
      | Outside Capital | Outside Fund | ZZ9   | Zed Office  | 5000000   |
    And the money lists' funds and folios have their "account entries"

  Scenario: A company admin sorts and pages a fund's entries, then picks another fund
    When I open the "/account_entries?filter=true" page
    Then the page should come from the app being tested
    And the money list should say it is showing the fund "Growth Fund"
    And the "account_entries" list should show "GR1, GR2, GR3" and not "IN1, ZZ9"
    And the "account_entries" list should have 6 rows
    And the row "Management Fee GR1" of the "account_entries" list should have the cells "GR1 | 11/03/{year} | Expense | Management Fee GR1 | ₹1,000.00"
    And the row "Management Fee GR1" of the "account_entries" list should have the buttons "Show, Edit"
    When I sort the "account_entries" list with its "Amount" link
    Then the "account_entries" list should show "Management Fee, Management Fee, Management Fee, Interest Earned, Interest Earned, Interest Earned" in this order
    When I sort the "account_entries" list with its "Amount" link
    Then the "account_entries" list should show "Interest Earned, Interest Earned, Interest Earned, Management Fee, Management Fee, Management Fee" in this order
    When I set the list to 4 rows a page
    Then the "account_entries" list should have 4 rows
    When I open the next page of the money list
    Then the "account_entries" list should have 2 rows
    When I filter the list to the fund "Income Fund"
    Then the "account_entries" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the page should come from the app being tested

  Scenario: Filter through the panel, then clear
    When I open the "/account_entries?filter=true" page
    And I filter the money list where "entry_type" "eq" "Income"
    Then the "account_entries" list should show "Interest Earned" and not "Management Fee"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "account_entries" list should show "Interest Earned, Management Fee" and not "IN1, ZZ9"

  Scenario: Change the columns
    Given my firm has no saved "AccountEntry" columns
    When I open the "/account_entries" page
    Then the "account_entries" table headings should be "ID, Folio, Reporting Date, Period, For, Entry Type, Name, Amount"
    When I open the columns panel
    And I remove the column "period"
    And I save the columns
    Then the columns panel should close
    And the "account_entries" table headings should be "ID, Folio, Reporting Date, For, Entry Type, Name, Amount"
    When I open the "/account_entries" page
    Then the page should come from the app being tested
    And the "account_entries" table headings should be "ID, Folio, Reporting Date, For, Entry Type, Name, Amount"

  Scenario: An employee sees only the entries of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/account_entries" page
    Then the page should come from the app being tested
    And the "account_entries" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the row "Management Fee IN1" of the "account_entries" list should have the buttons "Show"
    When I open the "/account_entries?fund_id={fund}" page
    Then the "account_entries" list should show "No account entry found" and not "GR1, GR2, GR3, IN1, ZZ9"
