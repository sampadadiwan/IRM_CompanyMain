@core
Feature: The widget form explains the picked widget type
  Under Widget Type, the form says what the widget shows, where its data comes from and what to know about it.

  Scenario: Every widget type has an explanation
    Then every dashboard widget type should have an explanation

  Scenario: Picking a widget type explains it, and changing the dashboard clears it
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    When I open the new widget form and pick "Aggre. Portfolio Investments" on the "Aggregated Portfolio Dashboard"
    Then the widget form should explain "Aggre. Portfolio Investments" with "across all the companies and funds"
    When I change the widget form's dashboard to "Fund Dashboard"
    Then the widget form should explain nothing
