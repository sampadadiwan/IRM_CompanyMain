@integrations @security
Feature: Your Slack app — access and isolation
  Only a company admin of the firm, with Integrations on and Slack enabled, sees or changes the firm's
  Slack app; employees, other firms and direct requests are refused.
  Worked examples: openspec/changes/slack-firm-owned-app/design.md#worked-examples (X2)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # X2 — Error case: only the signed-in firm's own app; Slack switched off for the firm; an employee, by page and by direct request
  @security @integration_stubs @rack_test
  Scenario: X2 Not an admin, other firm, Slack off
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    And Beta Partners has its own Slack app
    When I open Your Slack app
    Then I see my firm's own Slack app address, not Beta Partners'
    When I patch my Slack app details directly
    Then Beta Partners' Slack app is unchanged
    Given "slack" is switched off for my firm
    When I open Your Slack app
    Then I am denied access
    Given "slack" is switched on for my firm
    And I am not a company admin
    When I open Your Slack app
    Then I am denied access
    When I delete my Slack app directly
    Then I am denied access
    And my firm's Slack app has Client ID "4829301746.7712093384"
