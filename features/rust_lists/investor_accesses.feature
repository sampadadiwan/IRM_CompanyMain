# The firm-wide Stakeholder Users list. The Users tab of one stakeholder and its forms: features/core/investor_access*.feature
# Runs on either app: bundle exec cucumber features/rust_lists/investor_accesses.feature, or the same with RUST=true (see funds.feature)
# The firm-wide page has no search box and cannot be sorted: only the tab of one stakeholder starts DataTables
@core
Feature: Stakeholder Users list
  The Stakeholder Users list shows who at each stakeholder may sign in. Only a company admin may open it.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the core lists have these stakeholders:
      | name           | category      | city   | tags |
      | Banyan Trust   | Lead Investor | Pune   |      |
      | Cedar Partners | Co-Investor   | Mumbai |      |
      | Acacia Capital | Lead Investor | Delhi  |      |
    And the core lists have these stakeholder users:
      | stakeholder    | first name | last name | email               | approved |
      | Banyan Trust   | Meera      | Shah      | meera@example.com   | yes      |
      | Cedar Partners | Kabir      | Rao       | kabir@example.com   | no       |
      | Acacia Capital | Zoya       | Khan      | zoya@example.com    | yes      |

  Scenario: A company admin sees the users of the firm's stakeholders and filters them
    Given another firm's stakeholder "Someone Elses Stakeholder" has the user "Outsider"
    When I open the "/investor_accesses" page
    Then the page should come from the app being tested
    And the "investor_accesses" table headings should be "Stakeholder, User, Type, Email, Email Enabled, Phone, WhatsApp Enabled (Entity), WhatsApp Enabled (User), Approved, Granted By"
    And the "investor_accesses" list should have the rows "Banyan Trust, Cedar Partners, Acacia Capital" in any order
    And the "investor_accesses" list should link each name to its record
    And the row "Banyan Trust" of the "investor_accesses" list should say "Meera Shah, Employee, meera@example.com"
    And the row "Banyan Trust" of the "investor_accesses" list should have the buttons "UnApprove, Actions"
    And the row "Cedar Partners" of the "investor_accesses" list should have the buttons "Approve, Actions"
    And the row "Cedar Partners" of the "investor_accesses" list should offer "View, Edit, Delete, Notifications" in its menu
    When I open the "/investor_accesses?filter=true" page
    And I filter the list where "first_name" "eq" "Kabir"
    Then the "investor_accesses" list should have the rows "Cedar Partners" in any order
    And the page should come from the app being tested
    When I clear the list filter
    Then the "investor_accesses" list should have the rows "Banyan Trust, Cedar Partners, Acacia Capital" in any order

  Scenario: Change the columns
    Given my firm has no saved "InvestorAccess" columns
    When I open the "/investor_accesses" page
    And I open the columns panel
    And I remove the column "phone_with_code"
    And I remove the column "access_type"
    And I add the column "First Name"
    And I save the columns
    Then the "investor_accesses" table headings should include "First Name"
    When I open the "/investor_accesses" page
    Then the page should come from the app being tested
    And the "investor_accesses" table headings should be "Stakeholder, User, Email, Email Enabled, WhatsApp Enabled (Entity), WhatsApp Enabled (User), Approved, Granted By, First Name"

  Scenario: An employee may not open the list
    Given I am signed in as a plain employee of my firm
    When I open the "/investor_accesses" page
    Then I should be denied the page

  Scenario: More users than fit on one page
    Given the core lists have 9 more stakeholder users
    When I open the "/investor_accesses" page
    Then the page should come from the app being tested
    And the "investor_accesses" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "investor_accesses" list should have 2 rows
