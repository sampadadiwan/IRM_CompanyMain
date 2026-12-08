# add-support-assistant-coverage, card ⑤ — the list rules the new lookups read through, fixed for the screens
# too: tasks "assigned to me" and a non-admin's own notes stay within the firm the user is working in, and the
# fund team's dealing days are unchanged while an investor is still refused.
# Worked examples: openspec/changes/add-support-assistant-coverage/business-rules.md (§ 6)
@security @core
Feature: Task and note lists stay within the firm

  Background:
    Given there is a user "first_name=Meera;last_name=Iyer" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And Blue Peak, another firm, has the investor "Zoya Khan" and the formula "Blue Fee"
    And "Kiran Rao" is a Golden Angels employee without "enable_deals"
    And "Arun Shah" is a Golden Angels employee without "enable_deals"

  # H21 — Happy path: the company admin's task list is unchanged — every Golden Angels task
  Scenario: Admin's tasks unchanged
    Given "Golden Angels" has the task "Collect FATCA form" assigned to "Meera"
    And "Golden Angels" has the task "Send Q3 statement" assigned to "Kiran"
    And "Meera" signs in to CapHive
    When they open the tasks list
    Then the list shows "Collect FATCA form"
    And the list shows "Send Q3 statement"

  # H22 — Happy path: an employee still sees the tasks assigned to them
  Scenario: Employee's assigned tasks
    Given "Golden Angels" has the task "Send Q3 statement" assigned to "Kiran"
    And "Kiran" signs in to CapHive
    When they open the tasks list
    Then the list shows "Send Q3 statement"

  # E21 — Edge case: a task assigned to the user at another firm is not listed in this firm
  Scenario: Task assigned in another firm
    Given "Golden Angels" has the task "Golden Angels follow-up" assigned to "Arun"
    And "Blue Peak" has the task "Blue Peak follow-up" assigned to "Arun"
    And "Arun" signs in to CapHive
    When they open the tasks list
    Then the list shows "Golden Angels follow-up"
    And the list does not show "Blue Peak follow-up"

  # E22 — Edge case: a non-admin's own note written at another firm is not listed in this firm
  Scenario: Note written in another firm
    Given "Arun" wrote the note "Golden Angels call notes" at "Golden Angels"
    And "Arun" wrote the note "Blue Peak call notes" at "Blue Peak"
    And "Arun" signs in to CapHive
    When they open the notes list
    Then the list shows "Golden Angels call notes"
    And the list does not show "Blue Peak call notes"

  # E24 — Edge case: the fund team's dealing days are unchanged
  Scenario: GP dealing days unchanged
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund" with a dealing day on "2027-01-29"
    And "Meera" signs in to CapHive
    When they open the fund's dealing days
    Then the list shows "29/01/2027"

  # X17 — Error case: an investor opening the dealing page directly is still refused
  Scenario: Investor opens dealing days directly
    Given Golden Angels has the open-ended fund "Golden Angels Open Fund" with a dealing day on "2027-01-29"
    And Golden Angels' investor "Ravi Menon" signs in to CapHive
    When they open the fund's dealing days
    Then the list does not show "29/01/2027"
