# The Tasks list. Each choice of its filter bar, and the board: features/core/task_list_filters.feature, task_due_date_filtering.feature, task_board.feature
# Runs on either app: bundle exec cucumber features/rust_lists/tasks.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Tasks list
  The Tasks list shows the open tasks a user may see, with a filter bar and pages. It cannot be sorted.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my name on the core lists is "Meera Shah"
    And the core lists have these stakeholders:
      | name         | category      | city | tags |
      | Banyan Trust | Lead Investor | Pune |      |
    And the core lists have these tasks:
      | details          | for          | assigned to | category   | due | completed |
      | Send the report  | Banyan Trust | me          | Finance    | 5   | no        |
      | Check the papers | Banyan Trust | Asha Rao    | Compliance | -3  | no        |
      | Old errand       | Banyan Trust | me          | Finance    | -9  | yes       |

  Scenario: A company admin sees the firm's open tasks and filters them
    Given another firm has the core task "Someone elses task"
    When I open the "/tasks" page
    Then the page should come from the app being tested
    And the "tasks" table headings should be "Details, For, Assigned to, With, Due, Completed, Category"
    And the "tasks" list should show "Send the report, Check the papers" and not "Old errand, Someone elses task"
    And the row "Check the papers" of the "tasks" list should say "Banyan Trust, Asha, Delayed, Compliance"
    And the row "Send the report" of the "tasks" list should have the buttons "Edit, Show"
    And I should see the "New Task" button above the list
    When I choose "Compliance" in the task filter "q[category_eq]"
    Then the "tasks" list should show "Check the papers" and not "Send the report"
    And the page should come from the app being tested
    When I open the "/tasks?completed=all" page
    Then the page should come from the app being tested
    And the "tasks" list should show "Send the report, Check the papers, Old errand" and not "Someone elses task"
    When I open the "/tasks?filter=true" page
    And I filter the list where "category" "eq" "Finance"
    Then the "tasks" list should show "Send the report" and not "Check the papers"
    And the page should come from the app being tested
    When I clear the list filter
    Then the "tasks" list should show "Send the report, Check the papers" and not "Old errand"

  Scenario: An employee sees only the tasks given to them
    Given I am signed in as a plain employee of my firm
    And the core lists have these tasks:
      | details     | for          | assigned to | category | due | completed |
      | My own task | Banyan Trust | me          | Ops      | 2   | no        |
    When I open the "/tasks" page
    Then the page should come from the app being tested
    And the "tasks" list should show "My own task" and not "Send the report, Check the papers"

  Scenario: More tasks than fit on one page
    Given the core lists have 10 more tasks
    When I open the "/tasks" page
    Then the "tasks" list should have 10 rows
    When I open page 2 with the list's page links
    Then the "tasks" list should have 2 rows
