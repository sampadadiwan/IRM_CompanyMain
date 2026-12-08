# The Deals report email lists each deal's tasks due this week and overdue. It read t.title, which a
# Task does not have, so any deal with a task due made the email raise and it was never sent. It now
# shows the task's text (Task#display_details).
@ai @notification
Feature: Deals report email lists the deals' tasks

  Background:
    Given there is a user "first_name=DealAdmin" for an entity "name=DealTestFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an open deal with 1 active investor
    And a deals report agent emails "deals@example.com"

  # E — Edge case: a task due this week and an overdue one; the email is sent and names both
  Scenario: The report email is sent and lists tasks due and overdue
    Given the deal has a task "Send the term sheet to the lead investor" due in 3 days
    And the deal has a task "Chase the signed side letter" that was due 2 days ago
    When the deals report agent runs
    Then a deals report email should be sent to "deals@example.com"
    And the deals report email should mention "Send the term sheet to the lead investor"
    And the deals report email should mention "Chase the signed side letter"

  # H — Happy path: no tasks — the email is still sent, with no task sections
  Scenario: The report email is sent for a deal without tasks
    When the deals report agent runs
    Then a deals report email should be sent to "deals@example.com"
    And the deals report email should not mention "Overdue Tasks"
