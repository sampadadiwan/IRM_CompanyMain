# The Task Templates list. It has no search box
# Runs on either app: bundle exec cucumber features/rust_lists/task_templates.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Task Templates list
  The Task Templates list shows the firm's own templates and CapHive's, with sorting, filters and pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the core lists have these task templates:
      | details          | of           | for               | tags  | days |
      | Collect the PAN  | my firm      | IndividualKyc     | kyc   | 2    |
      | Approve the call | CapHive      | CapitalCall       | calls | 1    |
      | Book the entry   | my firm      | CapitalCommitment | books | 3    |
      | Outsiders task   | another firm | CapitalCall       | calls | 4    |

  Scenario: A company admin sees the firm's and CapHive's templates, sorts and filters them
    When I open the "/task_templates" page
    Then the page should come from the app being tested
    And the "task_templates" table headings should be "For, Tags, Details, #, Due In Days, Action, Help"
    And the "task_templates" list should show "Approve the call, Book the entry, Collect the PAN" in this order
    And the "task_templates" list should have 3 rows
    And the row "Collect the PAN" of the "task_templates" list should have the buttons "Show, Edit"
    And I should see the "New Task Template" button above the list
    When I sort the "task_templates" list with its "Due In Days" link
    Then the "task_templates" list should show "Approve the call, Collect the PAN, Book the entry" in this order
    When I sort the "task_templates" list with its "Due In Days" link
    Then the "task_templates" list should show "Book the entry, Collect the PAN, Approve the call" in this order
    When I open the "/task_templates?filter=true" page
    And I filter the list where "details" "cont" "Book"
    Then the "task_templates" list should show "Book the entry" and not "Collect the PAN, Approve the call"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "task_templates" list should show "Approve the call, Book the entry, Collect the PAN" and not "Outsiders task"

  # Rails offers New and Edit to everyone here, and refuses when they are opened
  Scenario: An employee sees the same templates
    Given I am signed in as a plain employee of my firm
    When I open the "/task_templates" page
    Then the page should come from the app being tested
    And the "task_templates" list should show "Approve the call, Book the entry, Collect the PAN" and not "Outsiders task"
    And the row "Collect the PAN" of the "task_templates" list should have the buttons "Show, Edit"
    And there should be no columns button

  Scenario: More templates than fit on one page
    Given the core lists have 9 more task templates
    When I open the "/task_templates" page
    Then the "task_templates" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "task_templates" list should have 2 rows

  # This list has no custom fields: its table has no form_type_id, which used to fail the save
  Scenario: Change the columns
    When I open the "/task_templates" page
    And I open the columns panel
    And I remove the column "help_link"
    And I save the columns
    Then the "task_templates" table headings should be "For, Tags, Details, #, Due In Days, Action"
    When I open the "/task_templates" page
    Then the page should come from the app being tested
    And the "task_templates" table headings should be "For, Tags, Details, #, Due In Days, Action"
