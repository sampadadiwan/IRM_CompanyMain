# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
@core
Feature: Distribution payments list
  What each folio was paid, in every fund a user may see.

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
    And the money lists' funds and folios have their "distribution payments"

  Scenario: A company admin finds, sorts and pages the firm's distribution payments
    Given the search server knows the "CapitalDistributionPayment" records
    When I open the "/capital_distribution_payments" page
    Then the page should come from the app being tested
    And the "capital_distribution_payments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    And the row "GR1" of the "capital_distribution_payments" list should have the cells "Meera Shah | GR1 | ₹50,000.00 | ₹40,000.00 | 11/03/2026 | Yes"
    And the row "GR1" of the "capital_distribution_payments" list should have the buttons "Show"
    When I sort the "capital_distribution_payments" list with its "Net Payable" link
    Then the "capital_distribution_payments" list should show "GR1, GR2, GR3, IN1" in this order
    When I sort the "capital_distribution_payments" list with its "Net Payable" link
    Then the "capital_distribution_payments" list should show "IN1, GR3, GR2, GR1" in this order
    When I search the table for "Ravi"
    Then the "capital_distribution_payments" list should show "GR2" and not "GR1, GR3, IN1"
    When I search the table for ""
    Then the "capital_distribution_payments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    When I set the list to 3 rows a page
    Then the "capital_distribution_payments" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "capital_distribution_payments" list should have 1 row

  Scenario: Filter through the panel, then clear
    When I open the "/capital_distribution_payments?filter=true" page
    And I filter the money list where "investor_name" "cont" "Acme"
    Then the "capital_distribution_payments" list should show "GR3" and not "GR1, GR2, IN1, ZZ9"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "capital_distribution_payments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"

  Scenario: Change the columns
    Given my firm has no saved "CapitalDistributionPayment" columns
    When I open the "/capital_distribution_payments" page
    Then the "capital_distribution_payments" table headings should be "Investing Entity, Folio No, Gross Payable, Net Payable, Payment Date, Completed"
    When I open the columns panel
    And I remove the column "completed"
    And I add the column "Stakeholder"
    And I save the columns
    Then the columns panel should close
    And the "capital_distribution_payments" table headings should be "Investing Entity, Folio No, Gross Payable, Net Payable, Payment Date, Stakeholder"
    When I open the "/capital_distribution_payments" page
    Then the page should come from the app being tested
    And the "capital_distribution_payments" table headings should be "Investing Entity, Folio No, Gross Payable, Net Payable, Payment Date, Stakeholder"

  Scenario: An employee sees only the payments of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/capital_distribution_payments" page
    Then the page should come from the app being tested
    And the "capital_distribution_payments" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the row "IN1" of the "capital_distribution_payments" list should have the buttons "Show"
