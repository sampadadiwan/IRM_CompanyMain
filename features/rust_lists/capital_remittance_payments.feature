# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
# The box above the table is jQuery DataTables': it sorts and searches the page the server sent.
@core
Feature: Remittance payments list
  The payments received, in every fund a user may see. The columns are fixed: no columns button.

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
    And the money lists' funds and folios have their "remittance payments"

  Scenario: A company admin finds, sorts, filters and pages the firm's payments
    When I open the "/capital_remittance_payments?filter=true" page
    Then the page should come from the app being tested
    And the "capital_remittance_payments" table headings should be "Fund, Investing Entity, Folio, Amount, Payment Date, Reference No"
    And the "capital_remittance_payments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    And the row "GR1" of the "capital_remittance_payments" list should have the cells "Growth Fund | Meera Shah | GR1 | ₹10,000.00 | 11/02/2026 | UTR-GR1"
    And the row "GR1" of the "capital_remittance_payments" list should have the buttons "Show"
    And there should be no columns button
    When I filter the money list where "reference_no" "cont" "GR"
    Then the "capital_remittance_payments" list should show "GR1, GR2, GR3" and not "IN1, ZZ9"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "capital_remittance_payments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    When I open the "/capital_remittance_payments?per_page=3" page
    Then the "capital_remittance_payments" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "capital_remittance_payments" list should have 1 row

  Scenario: An employee sees only the payments of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/capital_remittance_payments" page
    Then the page should come from the app being tested
    And the "capital_remittance_payments" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the row "IN1" of the "capital_remittance_payments" list should have the buttons "Show"
