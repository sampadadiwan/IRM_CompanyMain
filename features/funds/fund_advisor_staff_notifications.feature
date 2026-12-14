@fund_advisor_staff @funds @notification
Feature: Fund Advisors are staff of the firms they advise — who is told, and delivery
  Maker–checker requests and notices, the weekly task digest, and task and workflow emails reach a Fund Advisor
  with a staff grant wherever they are switched. Their role in a firm is their grant's there. Delivery is judged
  as if they were switched in, so they are only emailed what a switch would let them open; opening still needs it.
  Worked examples: openspec/changes/fund-advisor-staff-notifications/design.md#worked-examples
  (BaseNotifier skips email_enabled in the test env, so "is sent" asks each notification's email_enabled.)

  Background:
    Given the Fund Advisor staff cast exists
    And "Bob" prepared the call "Acme Capital Call #7"
    And "Bob" is working in "Birch Capital"

  # H1 — Happy path: Request approval asks Priya and Frank (approver grant, working in Birch)
  Scenario: H1 Request approval asks a switched-out advisor approver
    When "Bob" asks for approval of "Acme Capital Call #7"
    Then the request flash says "Approval requested from Priya Shah and Frank Stevens."
    And only "Priya, Frank" are asked to approve

  # H2 — Happy path: a withdrawn approval tells the checkers and the preparer, all advisors in Birch included
  Scenario: H2 Approval withdrawn reaches advisors
    When "Raj" withdraws the approval of "Acme Capital Call #7" by changing its figures
    Then only "Priya, Frank, Bob" are told the approval was withdrawn

  # H3 — Happy path: maker-checker turned off tells the admins and approvers — Frank yes, Bob (employee only) no
  Scenario: H3 Maker-checker turned off reaches an advisor approver
    When "Priya" turns maker-checker off
    Then only "Frank" are told maker-checker was turned off

  # H5 — Happy path: a task assigned to Frank while he works in Birch is emailed to him
  Scenario: H5 Task email reaches a switched-out advisor
    When "Priya" saves a task assigned to "Frank"
    Then the task email to "Frank" is sent

  # H8 — Happy path: the step-activation email and the later reminder reach Frank in Birch
  Scenario: H8 Workflow emails reach a switched-out advisor
    Given a workflow on Acme names "Frank" as actor
    When the workflow starts
    Then the workflow "step_activation" email to "Frank" is sent
    When the workflow reminder job runs 3 days later
    Then the workflow "reminder" email to "Frank" is sent

  # H9 — Happy path: the workflow's WhatsApp goes to Frank as staff of Acme
  Scenario: H9 Workflow WhatsApp reaches the advisor
    Given a workflow on Acme names "Frank" as actor
    And Acme sends workflow messages on WhatsApp
    When the workflow starts
    Then the workflow WhatsApp goes to "Frank"

  # H10 — Happy path: Maggie, working in Birch, gets Acme's digest with her 2 delayed Acme tasks
  Scenario: H10 Weekly digest reaches a switched-out advisor
    Given "Maggie" has 2 delayed tasks at "Acme Ventures"
    When the weekly digest runs
    Then "Maggie" gets the "Acme Ventures" digest counting 2 delayed

  # H11 — Happy path: Frank opens the call from Birch, is offered the switch, switches and approves
  Scenario: H11 From the email link to approval
    When "Frank" opens "Acme Capital Call #7" from the email link
    Then the Access Denied page tells them "Switch your persona to Acme Ventures"
    When "Frank" switches to "Acme Ventures" from the Access Denied page
    And "Frank" approves the call "Acme Capital Call #7" directly
    Then "Acme Capital Call #7" is now approved

  # E1 — Edge case: Frank switched INTO Acme is asked once and notified once
  Scenario: E1 A switched-in advisor is counted once
    Given "Frank" is working in "Acme Ventures"
    Then "Frank Stevens (Fund Advisor)" is listed once as staff of "Acme Ventures"
    When "Bob" asks for approval of "Acme Capital Call #7"
    Then "Frank" is asked to approve exactly once
    When "Priya" saves a task assigned to "Frank"
    Then "Frank" gets one task notification
    And the task email to "Frank" is sent

  # E2 — Edge case: Frank at home in his own firm is asked and emailed the same way
  Scenario: E2 An advisor at home
    Given "Frank" is at home
    When "Bob" asks for approval of "Acme Capital Call #7"
    Then only "Priya, Frank" are asked to approve
    When "Priya" saves a task assigned to "Frank"
    Then the task email to "Frank" is sent

  # E3 — Edge case: Frank is company admin in Birch, where he is switched; Acme judges him by his Acme grant
  Scenario: E3 Roles are the grant's in each firm, not the current persona's
    Given "Frank" has no edit access to Acme Fund I
    When "Bob" asks for approval of "Acme Capital Call #7"
    Then only "Priya" are asked to approve

  # E4 — Edge case: Bob's employee-only grant does not make him a checker
  Scenario: E4 An employee-only advisor is not a checker
    Given "Raj" prepared the call "Acme Capital Call #8"
    When "Raj" asks for approval of "Acme Capital Call #8"
    Then only "Priya, Frank" are asked to approve

  # E5 — Edge case: Frank prepared the call, so only Priya is asked
  Scenario: E5 An advisor preparer is not asked
    Given "Frank" prepared the call "Acme Capital Call #9"
    And "Frank" is working in "Birch Capital"
    When "Frank" asks for approval of "Acme Capital Call #9"
    Then only "Priya" are asked to approve

  # E9 — Edge case: after Frank's Acme grant is deleted the task keeps him, but no email goes and he isn't listed
  Scenario: E9 A deleted grant stops staff emails
    When "Priya" saves a task assigned to "Frank"
    And "Frank"'s grant on "Acme Ventures" is deleted
    And "Priya" edits the task's details
    Then the advisor-staff task is saved
    And the latest task email to "Frank" is not sent
    And the staff of "Acme Ventures" are listed as:
      | Bob Lee (Fund Advisor)     |
      | Maggie June (Fund Advisor) |
      | Priya Shah                 |
      | Raj Mehta                  |
    When "Priya" saves a task assigned to "Frank"
    Then the advisor-staff task is refused with "Assigned to must be in this record's firm"

  # E11 — Edge case: a task notice addressed to Dana (investor-only grant, not staff) is not emailed
  Scenario: E11 Only staff advisors pass the delivery gate
    When "Priya" saves a task assigned to "Frank"
    And the task notice is also addressed to "Dana"
    Then the task email to "Dana" is not sent

  # E12 — Edge case: Maggie is also the contact of her firm's LP folio with email off; that opt-out still wins
  Scenario: E12 A named contact's email opt-out still wins
    Given Maggie's firm is an LP of Acme Fund I with Maggie as its contact, email off
    When the LP document is sent to Maggie
    Then the LP document email to Maggie is not sent

  # E13 — Edge case: the template's Send email is off, so Frank gets no workflow email
  Scenario: E13 The template's email switch is respected
    Given a workflow on Acme names "Frank" as actor
    And the workflow template does not send email
    When the workflow starts
    Then the workflow "step_activation" email to "Frank" is not sent

  # E14 — Edge case: Maggie gets two digests, each counting only its own firm's tasks
  Scenario: E14 Two firms, two scoped digests
    Given "Maggie" has 2 delayed tasks at "Acme Ventures"
    And "Maggie" has 1 delayed tasks at "Birch Capital"
    When the weekly digest runs
    Then "Maggie" gets the "Acme Ventures" digest counting 2 delayed
    And "Maggie" gets the "Birch Capital" digest counting 1 delayed

  # X5 — Error case: approving Acme's call while switched into Birch is refused; the call stays unapproved
  Scenario: X5 Access is unchanged from another persona
    When "Frank" approves the call "Acme Capital Call #7" directly
    Then "Acme Capital Call #7" is still unapproved

  # E16 — Edge case: Bob is staff of Acme but has no KYC access; a KYC notice addressed to him is not emailed
  Scenario: E16 Staff advisors keep the KYC access check
    Given "Bob" has no edit access to Acme Fund I
    When a KYC updated notice for Harbor Pension is addressed to "Bob"
    Then the KYC email is not sent

  # X6 — Error case: magic links never expire, so once Frank's Acme grant is deleted his emailed link is refused;
  # while he is staff the same link records his vote from Birch
  Scenario: X6 A workflow link stops working when the advisor is no longer staff
    Given a workflow on Acme names "Frank, Bob" as actors
    When the workflow starts
    And "Bob" answers "Approved" with the workflow email link
    Then a response "Approved" is recorded for "Bob"
    When "Frank"'s grant on "Acme Ventures" is deleted
    And "Frank" answers "Approved" with the workflow email link
    Then the link is refused and no response is recorded for "Frank"

