# The Deal Steps list, on either app (see funds.feature for how to run it). It has no filter panel and no columns button.
@core
Feature: Deal steps list
  The steps of the investors in the firm's deals, in their order.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has the deals "Alpha Round, Bravo Round"
    And the deal "Alpha Round" has the steps "Send teaser, Sign NDA" for the investor "Asha Capital"
    And the deal "Bravo Round" has the steps "Agree terms" for the investor "Cedar Partners"

  Scenario: The steps of the firm's deals
    Given another firm has the deal "Someone Elses Round" with the investor "Someone Elses Investor"
    When I open the "/deal_activities" page
    Then the page should come from the app being tested
    And the "deal_activities" table headings should be "Sequence, Step, Deal, Potential Investment, By Date, Status, Done, Days"
    And the "deal_activities" list should have exactly the rows of "Send teaser, Sign NDA, Agree terms"
    And the "deal_activities" list should show "Send teaser, Sign NDA" in this order
    And the row "Sign NDA" of the "deal_activities" list should have the buttons "Show, Edit"

  Scenario: An employee sees the steps of the deals they were given, a page at a time, and may not edit them
    Given the deal "Alpha Round" has the steps "S1, S2, S3, S4, S5, S6, S7, S8, S9" for the investor "Birch Ventures"
    And I am signed in as a plain employee of my firm
    And I was given access to the deal "Alpha Round" to look only
    When I open the "/deal_activities" page
    Then the page should come from the app being tested
    And the "deal_activities" list should have 10 rows
    And the row "Sign NDA" of the "deal_activities" list should have the buttons "Show"
    When I open page 2 with the list's page links
    Then the "deal_activities" list should have 1 row
