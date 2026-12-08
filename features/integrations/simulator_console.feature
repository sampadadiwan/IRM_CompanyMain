@integrations
Feature: Simulator console — records, API log, faults and reset
  The console of a simulated connection shows what the simulated vendor holds, every request CapHive
  made to it, and lets you make it fail like the real vendor. CapHive's code stays real throughout.
  Worked examples: openspec/changes/integration-simulated-systems/business-rules.md § 2

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has a simulated Slack connection

  # H3 — Happy path: the console lists the simulated channel's messages, newest first
  @integration_stubs @rack_test
  Scenario: H3 Console lists records
    Given the simulated channel has messages "First", "Second" and "Third"
    When I open the console's "Message" records
    Then the console lists "Third", "Second", "First" in that order
    And the console has tabs "Channels, Users, Messages, API log, Faults"

  # H5 — Happy path: Reset reloads the starting data and clears faults and the log
  @integration_stubs @rack_test
  Scenario: H5 Reset
    Given the simulated channel has messages "One" and "Two"
    And a fault "unavailable" is set for "every" call
    When I reset the simulated system
    Then I should see "Reset to starting data"
    And the simulated system holds only its starting data
    And no fault is set and the API log is empty

  # H6 — Happy path: add, edit and delete a record from the console
  @integration_stubs @rack_test
  Scenario: H6 Add, edit and delete a record
    When I add a "Message" with "channel" "#simulated" and "text" "Hello from the console"
    Then I should see "Record saved"
    And the console record "Hello from the console" is from the console by Meera
    When I edit the record "Hello from the console" to "text" "Hello again"
    Then I should see "Record saved"
    When I delete the record "Hello again"
    Then I should see "Record deleted"
    And the simulated system has no live message "Hello again"

  # E1 — Edge case: a required field
  @integration_stubs @rack_test
  Scenario: E1 Required field missing
    When I add a "Channel" with "kind" "public"
    Then I should see "Name is required."

  # E2 — Edge case: too long
  @integration_stubs @rack_test
  Scenario: E2 Too long
    When I add a "Message" with "channel" "#simulated" and a text of 40001 characters
    Then I should see "Text is too long (at most 40000 characters)."

  # E3 — Edge case: value not allowed
  @integration_stubs @rack_test
  Scenario: E3 Value not allowed
    When I add a "Channel" with "name" "#ops" and "kind" "shared"
    Then I should see "Kind must be one of: public, private."

  # E4 — Edge case: a field the record type doesn't declare
  @integration_stubs @rack_test
  Scenario: E4 Undeclared field
    When I add a "Channel" with "name" "#ops" and "topic" "rates"
    Then I should see "Topic is not a field of Channel."
    And the simulated system has no channel "#ops"

  # E5 — Edge case: a full simulated system refuses more records
  @integration_stubs @rack_test
  Scenario: E5 Full
    Given the simulated system is full
    When I add a "Message" with "channel" "#simulated" and "text" "one more"
    Then I should see "This simulated system is full (5,000 records). Reset it or delete records."

  # E10 — Edge case: an every-call fault until cleared
  @integration_stubs @rack_test
  Scenario: E10 Every call until cleared
    When I set the fault "Temporarily down" for "Every call until cleared"
    Then I should see "Every call will fail until you clear the fault"
    When I send a test message on it
    Then I should see "Slack was unavailable. Try again shortly."
    When I send a test message on it
    Then I should see "Slack was unavailable. Try again shortly."
    And the console shows "Fault on: temporarily down (every call)"
    When I clear the fault
    Then I should see "Fault cleared"
    When I send a test message on it
    Then I should see "Test message sent"

  # E11 — Edge case: rate limited, with Slack's Retry-After
  @integration_stubs @rack_test
  Scenario: E11 Too many requests
    Given a fault "rate_limited" is set for "next" call
    When its Slack client posts a test message to its webhook
    Then the client reports a temporary failure with retry after 30 seconds
    And the newest API call shows status 429 and fault "Too many requests"

  # E14 — Edge case: values are shown as text
  @integration_stubs @rack_test
  Scenario: E14 Values shown as text
    Given the simulated channel has messages "<b>Hi</b> & *bold*"
    When I open the console's "Message" records
    Then the console shows the text "<b>Hi</b> & *bold*" literally

  # X5 — Error case: a field rejected by the vendor; the connection stays connected
  @integration_stubs @rack_test
  Scenario: X5 Field rejected
    Given a fault "field_rejected" is set for "next" call
    When I send a test message on it
    Then I should see "Slack rejected the message"
    And the simulated connection is still "connected"

  # X6 — Error case: a record type the schema doesn't declare
  @integration_stubs @rack_test
  Scenario: X6 Undeclared record type
    When I open the console's "File" records
    Then the console request is not found

  # X7 — Error case: access refused on the next call
  @integration_stubs @rack_test
  Scenario: X7 Access refused, next call
    Given there is another company admin "Kiran" in my entity
    And a fault "refused" is set for "next" call
    When I send a test message on it
    Then I should see "Slack refused the message: CapHive's access was removed. Reconnect to fix this."
    And the simulated connection is still "needs_reconnect"
    And "Meera" and "Kiran" each get 1 "needs_reconnect" alert
    And no fault is set

  # H9 — Happy path: a simulated Slack user types /caphive in the console; CapHive saves the note
  @integration_stubs @rack_test
  Scenario: H9 Console slash command
    Given there is an investor "Rhea Family Trust" in my entity
    And capture is on for my simulated Slack connection
    When I type "/caphive note Rhea Family Trust: called about Fund II" in the console as myself
    Then I should see "Saved to Rhea Family Trust as a note dated"
    And "Rhea Family Trust" has 1 note by "Meera" tagged "slack" saying "called about Fund II"

  # H10 — Happy path: Save to CapHive on a message opens CapHive's form in the console; saving it files the note
  @integration_stubs @rack_test
  Scenario: H10 Console shortcut and form
    Given there is an investor "Rhea Family Trust" in my entity
    And capture is on for my simulated Slack connection
    And the simulated channel has messages "Rhea wants 50L more"
    When I use Save to CapHive on "Rhea wants 50L more" in the console as myself
    Then the console shows an open form with the text "Rhea wants 50L more"
    When I pick "Rhea Family Trust" in the console form and save
    Then I should see "Saved to Rhea Family Trust as a note dated"
    And "Rhea Family Trust" has 1 note by "Meera" tagged "slack" saying "Rhea wants 50L more"
