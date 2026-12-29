# The Quick Links page: bars that open, not a table. No search box, sorting, filter panel or columns
# Runs on either app: bundle exec cucumber features/rust_lists/quick_links.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Quick Links list
  The Quick Links page shows the firm's own links and CapHive's, each with its steps.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"

  Scenario: The firm's links and CapHive's; only the firm's own may be changed
    Given the core lists have these quick links:
      | name         | of           | description    | step        |
      | Start Here   | CapHive      | First steps    | See funds   |
      | Banyan Setup | my firm      | How we do it   | Add a fund  |
      | Outsiders    | another firm | Not ours       |             |
    When I open the "/quick_links" page
    Then the page with the heading "Quick Links" should come from the app being tested
    And the quick links should be:
      | 1. Banyan Setup: How we do it |
      | 2. Start Here: First steps    |
    And I should see the "New Quick Link" button above the list
    When I open the quick link "Banyan Setup"
    Then the open quick link should show the step "Add a fund" and the buttons "Edit, Delete"
    When I open the "/quick_links" page
    And I open the quick link "Start Here"
    Then the open quick link should show the step "See funds" and the buttons ""

  # QuickLinkPolicy asks only for the firm: an employee may change the firm's own links
  Scenario: An employee gets the same buttons, and pages through many links
    Given the core lists have these quick links:
      | name         | of      | description  | step       |
      | Start Here   | CapHive | First steps  | See funds  |
      | Banyan Setup | my firm | How we do it | Add a fund |
    And I am signed in as a plain employee of my firm
    When I open the "/quick_links" page
    And I open the quick link "Banyan Setup"
    Then the page with the heading "Quick Links" should come from the app being tested
    And the open quick link should show the step "Add a fund" and the buttons "Edit, Delete"
    Given the core lists have 10 more quick links
    When I open the "/quick_links" page
    Then there should be 10 quick links on the page
    When I open page 2 with the list's page links
    Then there should be 2 quick links on the page
