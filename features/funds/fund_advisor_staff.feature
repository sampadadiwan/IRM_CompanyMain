@fund_advisor_staff @funds
Feature: Fund Advisors are staff of the firms they advise — pickers and checks
  A Fund Advisor whose grant on a firm has a staff role (employee, approver, company admin) can be picked as a
  task assignee, a workflow actor or owner, and a task import assignee, wherever they are switched. Nobody else can.
  Worked examples: openspec/changes/fund-advisor-staff-notifications/design.md#worked-examples

  Background:
    Given the Fund Advisor staff cast exists

  # H4 — Happy path: Priya's Assigned to list offers Frank (switched into Birch) as a Fund Advisor, and the task saves
  Scenario: H4 The task form lists and accepts a switched-out advisor
    When "Priya" opens New Task
    Then the Assigned to list offers "Frank Stevens (Fund Advisor)"
    And the Assigned to list offers "Raj Mehta"
    When "Priya" saves a task assigned to "Frank"
    Then the advisor-staff task is saved

  # H6 — Happy path: a task import row with Frank's email assigns the task to him
  Scenario: H6 The task import assigns an advisor
    When Acme imports a task assigned to "frank.stevens@fas.test"
    Then the imported task is assigned to "Frank"

  # H7 — Happy path: a workflow step with owner Frank and actors Frank + Bob saves while both work in Birch
  Scenario: H7 Workflow owner and actors can be advisors
    When Priya saves a workflow step with owner "Frank" and actors "Frank, Bob"
    Then the workflow step is saved

  # E6 — Edge case: an rm-only grant does not make Rita staff
  Scenario: E6 An rm-only advisor is not staff
    Then the staff of "Acme Ventures" are listed as:
      | Bob Lee (Fund Advisor)       |
      | Frank Stevens (Fund Advisor) |
      | Maggie June (Fund Advisor)   |
      | Priya Shah                   |
      | Raj Mehta                    |

  # E7 — Edge case: an investor-only grant (an advisor acting for an LP) does not make Dana staff
  Scenario: E7 An investor-only advisor is not staff
    When "Priya" opens New Task
    Then the Assigned to list does not offer "Dana Park"
    When Priya saves a workflow step with owner "" and actors "Dana"
    Then the workflow step is refused with "All actors must be staff of this organisation (employees or Fund Advisors)"

  # E8 — Edge case: a deactivated advisor (Ian) is left out
  Scenario: E8 A deactivated advisor is not staff
    When "Priya" opens New Task
    Then the Assigned to list does not offer "Ian Ross"

  # E10 — Edge case: a deactivated firm counts its employees only, no advisors
  Scenario: E10 A deactivated firm has no advisor staff
    Given "Acme Ventures" is deactivated as a company
    Then the staff of "Acme Ventures" are listed as:
      | Priya Shah |
      | Raj Mehta  |

  # E15 — Edge case: the nightly job creates recurring task occurrences for Frank while he works in Birch
  Scenario: E15 Recurring tasks for a switched-out advisor are created
    Given a weekly recurring task is assigned to "Frank"
    When the recurring task generator runs
    Then recurring tasks are created for "Frank"

  # X1 — Error case: Carl of Cedar is not offered and is refused; a staff name with HTML shows as text
  Scenario: X1 A user of another firm is refused as assignee
    Given a staff member named "<b>Bold</b>" exists at Acme
    When "Priya" opens New Task
    Then the Assigned to list does not offer "Carl Ng"
    And the page shows the name "<b>Bold</b>" as text
    When "Priya" saves a task assigned to "Carl"
    Then the advisor-staff task is refused with "Assigned to must be in this record's firm"

  # X2 — Error case: an investor-only advisor sent as an actor is refused
  Scenario: X2 A non-staff actor is refused
    When Priya saves a workflow step with owner "Priya" and actors "Dana"
    Then the workflow step is refused with "All actors must be staff of this organisation (employees or Fund Advisors)"

  # X3 — Error case: a user of another firm sent as the step owner is refused
  Scenario: X3 A non-staff owner is refused
    When Priya saves a workflow step with owner "Carl" and actors "Priya"
    Then the workflow step is refused with "Owner user must be staff of this organisation (employees or Fund Advisors)"

  # X4 — Error case: a task import row naming Carl fails with the importer's message
  Scenario: X4 The task import refuses a non-staff assignee
    When Acme imports a task assigned to "carl.ng@fas.test"
    Then the import row fails with "Assignee not found: carl.ng@fas.test"
