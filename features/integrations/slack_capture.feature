@integrations
Feature: Capture from Slack — the shortcut, the form and /caphive
  Slack's own request shapes, signed with the test signing secret; Slack's API (users.info,
  views.open) is stubbed. Notes, tasks and calendar events.
  Worked examples: openspec/changes/slack-capture/business-rules.md § 2 and § 3

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah;email=meera@alphacap.com" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the capture people are set up
    And my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack knows the workspace's users
    And Slack opens forms

  # H6 — Happy path: the shortcut opens the form, prefilled
  @integration_stubs @rack_test
  Scenario: H6 Form opens
    When Raj uses Save to CapHive on Asha's message "Rhea called: wants to increase commitment by 50L in Fund II"
    Then Slack was asked to open a form with an investor search, today's date and the text "Rhea called: wants to increase commitment by 50L in Fund II"
    And the form says "Posted by Asha Menon in #fund-ops"

  # H7 — Happy path: submitting the form saves the note and updates the view
  @integration_stubs @rack_test
  Scenario: H7 Saved from the form
    When Raj submits the form for Asha's message with investor "Rhea Family Trust" and text "Rhea called: wants 50L"
    Then the form is updated to "Saved to Rhea Family Trust as a note dated"
    And the form links "Open in CapHive"
    And "Rhea Family Trust" has 1 note by "Raj" tagged "slack" saying "Rhea called: wants 50L"

  # slack-firm-owned-app H7 — Happy path: a command to the firm's own address, signed with its own app's secret, saves the note
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app H7 Saved through the firm's own app
    When Raj types "/caphive note Rhea Family Trust: wants Q3 statement early"
    Then the inbound answer is 200
    And Raj is told privately "Saved to Rhea Family Trust as a note dated"
    And "Rhea Family Trust" has 1 note by "Raj" tagged "slack" saying "wants Q3 statement early"
    And my firm's Slack app was verified just now

  # slack-firm-owned-app H10 — Happy path: the form shows only the chosen kind's fields; switching to Task shows Assign to and keeps the text
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app H10 Switching the form to a task
    Given Slack updates forms
    When Raj uses Save to CapHive on Asha's message "Send Rhea the Q3 statement"
    Then the form opened with the fields "Save as, Investor, Date, Text"
    When Raj switches the form's Save as to "task"
    Then CapHive answered Slack with nothing to show
    And Slack was asked to update the form to the fields "Save as, Investor, Due date, Text, Assign to"
    And the updated form has "Task" chosen as Save as and the text "Send Rhea the Q3 statement"

  # slack-firm-owned-app H11 — Happy path: switching to a calendar event shows its start and end times
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app H11 Switching the form to an event
    Given Slack updates forms
    When Raj uses Save to CapHive on Asha's message "Call with Rhea"
    And Raj switches the form's Save as to "event"
    Then Slack was asked to update the form to the fields "Save as, Investor, Day, Text, Starts, Ends"

  # slack-firm-owned-app E12 — Edge case: a kind this connection doesn't save leaves the form as it is
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app E12 Kind not saved by this connection
    Given Slack updates forms
    And "Slack · #fund-ops" saves only "note" from Slack
    When Raj uses Save to CapHive on Asha's message "Send Rhea the Q3 statement"
    And Raj switches the form's Save as to "task"
    Then CapHive answered Slack with nothing to show
    And Slack was not asked to update the form

  # slack-firm-owned-app E13 — Edge case: Slack refuses an update from an older copy of the form (changed again quickly); nothing breaks
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app E13 A newer change wins
    Given Slack refuses form updates from an older copy
    When Raj uses Save to CapHive on Asha's message "Send Rhea the Q3 statement"
    And Raj switches the form's Save as to "task"
    Then CapHive answered Slack with nothing to show

  # slack-firm-owned-app X16 — Security: a kind change for a form CapHive did not open is refused and Slack is not called
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app X16 Kind change for another form
    Given Slack updates forms
    When a kind change arrives for a form CapHive did not open
    Then the inbound answer is 401
    And Slack was not asked to update the form

  # H8 — Happy path: a command with an exact match saves straight away
  @integration_stubs @rack_test
  Scenario: H8 Command exact match
    When Raj types "/caphive note Rhea Family Trust: met at the AGM, keen on Fund II"
    Then Raj is told privately "Saved to Rhea Family Trust as a note dated"
    And Raj's private reply links "Open in CapHive"
    And "Rhea Family Trust" has 1 note by "Raj" tagged "slack" saying "met at the AGM, keen on Fund II"

  # H9 — Happy path: help, for anyone
  @integration_stubs @rack_test
  Scenario: H9 Help
    When Sam types "/caphive help"
    Then Sam is told privately "Save to CapHive"
    And Sam is told privately "/caphive note <investor>: <text>"

  # H10 — Happy path: reconnecting grants the capture permissions
  @integration_stubs @rack_test
  Scenario: H10 Reconnect grants permissions
    Given the Slack connection was granted "incoming-webhook" only
    And the connection is subscribed to "capital_call.approved" and has 2 activity entries
    When I open the Capture tab of "Slack · #fund-ops"
    Then I should see "Reconnect Slack to allow saving messages into CapHive."
    When Meera reconnects Slack and Slack grants "incoming-webhook,commands,users:read,users:read.email"
    And I open the Capture tab of "Slack · #fund-ops"
    Then I should see "Allow saving from Slack"
    And "Slack · #fund-ops" is subscribed to "capital_call.approved"

  # H11 — Happy path: a task by command, due date and assignee parsed
  @integration_stubs @rack_test
  Scenario: H11 Task by command
    When Meera types "/caphive task Rhea Family Trust: chase KYC documents due Nov 28 @Raj"
    Then Meera is told privately "Saved to Rhea Family Trust as a task for Raj Iyer, due Nov 28"
    And "Rhea Family Trust" has a task "chase KYC documents" assigned to "Raj" due on the next "Nov 28"

  # H12 — Happy path: a calendar event by command, with times
  @integration_stubs @rack_test
  Scenario: H12 Event by command
    When Raj types "/caphive event Rhea Family Trust: AGM follow-up call Nov 25 15:00-15:30"
    Then Raj is told privately "Saved to Rhea Family Trust's calendar: AGM follow-up call"
    And "Rhea Family Trust" has an event "AGM follow-up call" from "15:00" to "15:30" on the next "Nov 25"

  # E12 — Edge case: the shortcut on a message already saved says so
  @integration_stubs @rack_test
  Scenario: E12 Already saved
    Given Raj submitted the form for Asha's message with investor "Rhea Family Trust" and text "wants 50L"
    When Raj uses Save to CapHive on Asha's message "wants 50L"
    Then the form says "Already saved to Rhea Family Trust on"
    And the form has "Rhea Family Trust" chosen

  # E13 — Edge case: mentions and links become plain text
  @integration_stubs @rack_test
  Scenario: E13 Mentions and links
    When Raj uses Save to CapHive on Asha's message "*Call* <@U0RAJ> re <https://docs.example.com/x|the deck>"
    Then Slack was asked to open a form with the text "Call @Raj Iyer re the deck (https://docs.example.com/x)"

  # E14 — Edge case: attachments are counted, not saved
  @integration_stubs @rack_test
  Scenario: E14 Attachments
    When Raj uses Save to CapHive on Asha's message "see files" with 2 files
    Then Slack was asked to open a form with the text "see files (2 attachments in Slack not saved)"

  # E15 — Edge case: several matches open the form with them
  @integration_stubs @rack_test
  Scenario: E15 Several matches
    When Raj types "/caphive note Rhea: called back"
    Then Slack was asked to open a form with the investors "Rhea Capital LLP, Rhea Family Trust" and the text "called back"

  # E16 — Edge case: no match opens the form with a hint
  @integration_stubs @rack_test
  Scenario: E16 No match
    When Raj types "/caphive note Zeta: hello"
    Then the form's investor hint is "No investor you can access matches “Zeta”."

  # E17 — Edge case: no colon → usage
  @integration_stubs @rack_test
  Scenario: E17 No colon
    When Raj types "/caphive note Rhea Family Trust met at AGM"
    Then Raj is told privately "Use /caphive note <investor>: <text>"

  # E18 — Edge case: the exact match ignores case
  @integration_stubs @rack_test
  Scenario: E18 Case-insensitive exact
    When Raj types "/caphive note rhea family trust: hi"
    Then "Rhea Family Trust" has 1 note by "Raj" tagged "slack" saying "hi"

  # E19 — Edge case: a task from the form, assigned with Slack's user picker
  @integration_stubs @rack_test
  Scenario: E19 Task from the form
    When Meera submits the form as a "task" for Asha's message with investor "Rhea Family Trust", text "send deck", date "2026-12-01" and assignee "U0RAJ"
    Then "Rhea Family Trust" has a task "send deck" assigned to "Raj" due on "2026-12-01"

  # E20 — Edge case: a task with no assignee is the sender's
  @integration_stubs @rack_test
  Scenario: E20 Task without assignee
    When Meera types "/caphive task Rhea Family Trust: call back"
    Then "Rhea Family Trust" has a task "call back" assigned to "Meera" with no due date

  # E23 — Edge case: CapHive's own rules decide — read-only access to an investor can't add a task
  @integration_stubs @rack_test
  Scenario: E23 Task refused by the user's access
    When Raj types "/caphive task Rhea Family Trust: call back"
    Then Raj is told privately "You don't have access to that investor in CapHive."
    And "Rhea Family Trust" has no tasks

  # E21 — Edge case: an event with a date alone is all day
  @integration_stubs @rack_test
  Scenario: E21 All-day event
    When Raj types "/caphive event Rhea Family Trust: Fund II closing Dec 15"
    Then "Rhea Family Trust" has an all-day event "Fund II closing" on the next "Dec 15"

  # E22 — Edge case: an event that ends before it starts is refused
  @integration_stubs @rack_test
  Scenario: E22 Event ends before it starts
    When Raj types "/caphive event Rhea Family Trust: call Nov 25 16:00-15:00"
    Then Raj is told privately "The event ends before it starts."
    And "Rhea Family Trust" has no events

  # X15 — Error case: an old connection without capture permissions
  @integration_stubs @rack_test
  Scenario: X15 Old connection
    Given the Slack connection was granted "incoming-webhook" only
    When Raj uses Save to CapHive on Asha's message "hello"
    Then Raj is told privately "CapHive needs extra Slack permissions to save messages. Ask a CapHive company admin to reconnect Slack."
    And "Rhea Family Trust" has no notes

  # X17 — Error case: an inaccessible investor's name is treated as no match
  @integration_stubs @rack_test
  Scenario: X17 Command for an inaccessible investor name
    When Raj types "/caphive note Nadia Holdings: hi"
    Then the form's investor hint is "No investor you can access matches “Nadia Holdings”."
    And "Nadia Holdings" has no notes
