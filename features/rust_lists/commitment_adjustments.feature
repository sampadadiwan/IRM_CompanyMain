# The same file runs on Rails, or on the Rust app with RUST=true (features/support/rust_backend.rb).
@core
Feature: Commitment adjustments list
  The changes made to commitments, in every fund a user may see, newest first.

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
    And the money lists' funds and folios have their "adjustments"

  Scenario: A company admin finds, sorts and pages the firm's adjustments
    Given the search server knows the "CommitmentAdjustment" records
    When I open the "/commitment_adjustments" page
    Then the page should come from the app being tested
    And the "commitment_adjustments" list should show "Top up of IN1, Top up of GR3, Top up of GR2, Top up of GR1" in this order
    And the "commitment_adjustments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    And the row "Top up of GR1" of the "commitment_adjustments" list should have the cells "Top Up | ₹10,00,000.00 | ₹10,000.00 | ₹10,10,000.00 | Top up of GR1 | 11/01/2026"
    And the row "Top up of GR1" of the "commitment_adjustments" list should have the buttons "Show"
    When I sort the "commitment_adjustments" list with its "Amount" link
    Then the "commitment_adjustments" list should show "GR1, GR2, GR3, IN1" in this order
    When I sort the "commitment_adjustments" list with its "Amount" link
    Then the "commitment_adjustments" list should show "IN1, GR3, GR2, GR1" in this order
    When I search the table for "GR2"
    Then the "commitment_adjustments" list should show "GR2" and not "GR1, GR3, IN1"
    When I search the table for ""
    Then the "commitment_adjustments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"
    When I set the list to 3 rows a page
    Then the "commitment_adjustments" list should have 3 rows
    When I open page 2 with the list's page links
    Then the "commitment_adjustments" list should have 1 row

  Scenario: Filter through the panel, then clear
    When I open the "/commitment_adjustments?filter=true" page
    And I filter the list where "reason" "cont" "IN1"
    Then the "commitment_adjustments" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "commitment_adjustments" list should show "GR1, GR2, GR3, IN1" and not "ZZ9"

  Scenario: Change the columns
    When I open the "/commitment_adjustments" page
    Then the "commitment_adjustments" table headings should be "Adjustment Type, Pre Adjustment, Amount, Post Adjustment, Reason, As Of"
    When I open the columns panel
    And I remove the column "pre_adjustment"
    And I add the column "Transfer Date"
    And I save the columns
    Then the columns panel should close
    And the "commitment_adjustments" table headings should be "Adjustment Type, Amount, Post Adjustment, Reason, As Of, Transfer Date"
    When I open the "/commitment_adjustments" page
    Then the page should come from the app being tested
    And the "commitment_adjustments" table headings should be "Adjustment Type, Amount, Post Adjustment, Reason, As Of, Transfer Date"

  Scenario: An employee sees only the adjustments of the funds they were given
    Given I am signed in as a plain employee of my firm
    And I was given access to the fund "Income Fund" to look only
    When I open the "/commitment_adjustments" page
    Then the page should come from the app being tested
    And the "commitment_adjustments" list should show "IN1" and not "GR1, GR2, GR3, ZZ9"
    And the row "IN1" of the "commitment_adjustments" list should have the buttons "Show"
