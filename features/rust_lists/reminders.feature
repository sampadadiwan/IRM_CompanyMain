# The Reminders list. It has no search, sorting, filter panel, columns or pages
# Runs on either app: bundle exec cucumber features/rust_lists/reminders.feature, or the same with RUST=true (see funds.feature)
@core
Feature: Reminders list
  The Reminders list shows the firm's reminders, the latest due date first.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the core lists have these reminders:
      | note           | email             | due | sent |
      | Call the bank  | meera@example.com | 2   | no   |
      | File the form  | asha@example.com  | 9   | no   |
      | Renew the lease | zoya@example.com | -4  | yes  |
    And another firm has the core reminder "Someone elses reminder"

  Scenario: A company admin sees the firm's reminders, and the sent ones alone
    When I open the "/reminders" page
    Then the page should come from the app being tested
    And the "reminders" table headings should be "Note, Email, Due Date, Sent"
    And the "reminders" list should have the rows "File the form, Call the bank, Renew the lease" in this order
    And the row "Call the bank" of the "reminders" list should say "meera@example.com, No"
    And the row "Call the bank" of the "reminders" list should have the buttons "Show, Edit"
    When I open the "/reminders?sent=true" page
    Then the page should come from the app being tested
    And the "reminders" list should have the rows "Renew the lease" in this order

  # ReminderPolicy asks only for the firm: an employee may see and edit every reminder of it
  Scenario: An employee sees the same reminders
    Given I am signed in as a plain employee of my firm
    When I open the "/reminders" page
    Then the page should come from the app being tested
    And the "reminders" list should have the rows "File the form, Call the bank, Renew the lease" in this order
    And the row "Call the bank" of the "reminders" list should have the buttons "Show, Edit"
