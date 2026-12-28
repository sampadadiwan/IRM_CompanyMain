@integrations @notification
Feature: Capture into CapHive — the connector-neutral foundation
  A person in another system saves a message into CapHive as a note, as themselves. Proven with the
  Test messenger (a stand-in connector); Slack's own requests are in slack_capture.feature.
  Worked examples: openspec/changes/slack-capture/business-rules.md § 1

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah;email=meera@alphacap.com" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the capture people are set up
    And my entity has a Test messenger connection to workspace "T0ALPHA" with capture on

  # H1 — Happy path: the note is saved as Raj, with the source line, a matched record and an Activity entry
  @integration_stubs @rack_test
  Scenario: H1 Note saved
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "Rhea called: wants to increase commitment by 50L in Fund II" from message "C0FUND/1732086000.123456"
    Then the sender is told "Saved to Rhea Family Trust as a note dated"
    And "Rhea Family Trust" has 1 note by "Raj" tagged "test messenger" saying "Rhea called: wants to increase commitment by 50L in Fund II"
    And that note's source line reads "Saved from Test messenger: #fund-ops, posted by Asha Menon"
    And the message "C0FUND/1732086000.123456" is matched to that note
    And the connection's Activity shows "Note saved · Rhea Family Trust · by Raj Iyer"

  # H2 — Happy path: search shows only investors Raj can access
  @integration_stubs @rack_test
  Scenario: H2 Search hides inaccessible investors
    When "U0RAJ" searches for "Rhea"
    Then the options are exactly "Rhea Capital LLP, Rhea Family Trust"
    When "U0RAJ" searches for "a"
    Then the options do not include "Nadia Holdings"

  # H3 — Happy path: saving the same message again updates the note
  @integration_stubs @rack_test
  Scenario: H3 Saved again updates
    Given "U0RAJ" captured a note on "Rhea Family Trust" with text "wants 50L" from message "C0FUND/1732086000.123456"
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "wants 75L" from message "C0FUND/1732086000.123456"
    Then "Rhea Family Trust" has 1 note by "Raj" tagged "test messenger" saying "wants 75L"

  # H4 — Happy path: an admin switches capture on
  @integration_stubs @rack_test
  Scenario: H4 Admin switches capture on
    Given capture is switched off for "Test messenger · ops"
    When I switch capture on for "Test messenger · ops"
    Then I should see "People in Alpha Capital's Test messenger can now save messages to CapHive."
    And capture is on for "Test messenger · ops"
    And a security event "integration.capture_on" is recorded

  # H5 — Happy path: a remembered match isn't looked up again within 24 hours
  @integration_stubs @rack_test
  Scenario: H5 Sender match remembered
    Given "U0RAJ" captured a note on "Rhea Family Trust" with text "first" from message "C0FUND/1732086000.000001"
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "second" from message "C0FUND/1732086000.000002"
    Then the sender's email was looked up 1 time
    And the sender is told "Saved to Rhea Family Trust"

  # E1 — Edge case: after 24 hours the match is re-checked; a deactivated user is refused
  @integration_stubs @rack_test
  Scenario: E1 Match re-checked after 24h
    Given "U0RAJ" captured a note on "Rhea Family Trust" with text "first" from message "C0FUND/1732086000.000001"
    And the match for "U0RAJ" was made 25 hours ago
    And "U0RAJ"'s email now resolves to "dev@alphacap.com"
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "second" from message "C0FUND/1732086000.000002"
    Then the sender is told "Your Test messenger email (dev@alphacap.com) doesn't match an active CapHive user at Alpha Capital."
    And there is no match for "U0RAJ"

  # E2 — Edge case: a note edited in CapHive since isn't overwritten
  @integration_stubs @rack_test
  Scenario: E2 Edited in CapHive since
    Given "U0RAJ" captured a note on "Rhea Family Trust" with text "wants 50L" from message "C0FUND/1732086000.123456"
    And Meera edits that note's text to "Edited by Meera"
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "wants 75L" from message "C0FUND/1732086000.123456"
    Then the sender is told "That note was edited in CapHive, so it wasn't changed."
    And that note says "Edited by Meera"

  # E3 — Edge case: HTML stays text
  @integration_stubs @rack_test
  Scenario: E3 HTML stays text
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "<script>alert(1)</script><b>Rhea</b>"
    And I open that note's investor page
    Then the page shows "<script>alert(1)</script><b>Rhea</b>" as text

  # E4 — Edge case: exactly 10,000 characters is saved
  @integration_stubs @rack_test
  Scenario: E4 Exactly 10,000 characters
    When "U0RAJ" captures a note on "Rhea Family Trust" with a text of 10000 characters
    Then the sender is told "Saved to Rhea Family Trust"

  # E5 — Edge case: 10,001 characters is refused
  @integration_stubs @rack_test
  Scenario: E5 10,001 characters
    When "U0RAJ" captures a note on "Rhea Family Trust" with a text of 10001 characters
    Then the sender is told "Notes saved from Slack are limited to 10,000 characters."
    And "Rhea Family Trust" has no notes

  # E6 — Edge case: whitespace only is refused
  @integration_stubs @rack_test
  Scenario: E6 Whitespace only
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "   \n "
    Then the sender is told "Add some text to save as a note."

  # E7 — Edge case: two connections in one firm — the oldest takes the request
  @integration_stubs @rack_test
  Scenario: E7 Two connections, one firm
    Given my entity also has a newer Test messenger connection "Test messenger · deals" to workspace "T0ALPHA" with capture on
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello"
    Then the connection's Activity shows "Note saved · Rhea Family Trust · by Raj Iyer"
    And "Test messenger · deals" has no activity

  # E8 — Edge case: a refusal is logged on the connection
  @integration_stubs @rack_test
  Scenario: E8 Refusal logged
    When "U0SAM" captures a note on "Rhea Family Trust" with text "hello"
    Then the connection's Activity shows "Skipped" with "no CapHive user for sam@contractor.io"

  # E9 — Edge case: without capture permissions there is no switch, and a direct request is refused
  @integration_stubs @rack_test
  Scenario: E9 Missing permissions
    Given capture is switched off for "Test messenger · ops"
    And "Test messenger · ops" has not granted capture permissions
    When I open the Capture tab of "Test messenger · ops"
    Then I should see "Reconnect Test messenger to allow saving messages into CapHive."
    And I should not see "Allow saving from Test messenger"
    When I post the capture switch on for "Test messenger · ops" directly
    Then capture is off for "Test messenger · ops"

  # E10 — Edge case: an unknown record type is refused
  @integration_stubs @rack_test
  Scenario: E10 Unknown record type
    When "U0RAJ" captures a "document" on "Rhea Family Trust" with text "hello"
    Then the sender is told "That isn't something CapHive can save from Test messenger yet."
    And "Rhea Family Trust" has no notes

  # E11 — Edge case: a past date is kept
  @integration_stubs @rack_test
  Scenario: E11 Past date
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "met at AGM" dated "2026-11-02"
    Then that note is dated "2026-11-02"

  # X1 — Error case: a bad signature
  @integration_stubs @rack_test
  Scenario: X1 Bad signature
    When "U0RAJ" sends a capture with a wrong signature
    Then the inbound answer is 401
    And "Rhea Family Trust" has no notes
    And no connection has capture activity

  # X2 — Error case: a stale timestamp
  @integration_stubs @rack_test
  Scenario: X2 Stale timestamp
    When "U0RAJ" sends a capture signed 6 minutes ago
    Then the inbound answer is 401
    And "Rhea Family Trust" has no notes

  # X3 — Error case: a workspace that isn't connected
  @integration_stubs @rack_test
  Scenario: X3 Workspace not connected
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello" from workspace "T0OTHER"
    Then the sender is told "This Test messenger workspace isn't connected to CapHive."

  # X4 — Error case: capture switched off
  @integration_stubs @rack_test
  Scenario: X4 Capture off
    Given capture is switched off for "Test messenger · ops"
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "Saving from Test messenger isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations."

  # X6 — Error case: an unhealthy connection (paused, then needs reconnecting)
  @integration_stubs @rack_test
  Scenario: X6 Unhealthy connection
    Given "Test messenger · ops" is "paused"
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "CapHive's Test messenger connection needs attention. Ask a CapHive company admin to check Settings › Integrations."
    Given "Test messenger · ops" is "needs_reconnect"
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "CapHive's Test messenger connection needs attention. Ask a CapHive company admin to check Settings › Integrations."

  # X7 — Error case: the firm's integrations are off
  @integration_stubs @rack_test
  Scenario: X7 Firm integrations off
    Given the entity has integrations switched off
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "CapHive integrations are switched off for your firm."

  # X8 — Error case: no matching CapHive user
  @integration_stubs @rack_test
  Scenario: X8 No matching user
    When "U0SAM" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "Your Test messenger email (sam@contractor.io) doesn't match an active CapHive user at Alpha Capital."

  # X9 — Error case: a deactivated user
  @integration_stubs @rack_test
  Scenario: X9 Deactivated user
    When "U0DEV" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "Your Test messenger email (dev@alphacap.com) doesn't match an active CapHive user at Alpha Capital."

  # X14 — Error case: more than 60 requests a minute from one workspace
  @integration_stubs @rack_test
  Scenario: X14 Rate limit
    Given workspace "T0ALPHA" has sent 60 capture requests this minute
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello"
    Then the inbound answer is 429
    And "Rhea Family Trust" has no notes

  # slack-firm-owned-app E9 — Edge case: the old address stops working once the firm's app is removed
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app E9 Old address after removal
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack knows the workspace's users
    And Slack accepts revoke requests for every channel
    And I note my firm's Slack app address
    And my firm's Slack app has been removed
    When Raj types "/caphive help" at my firm's old Slack app address
    Then the inbound answer is 404
    And no connection has capture activity

  # slack-firm-owned-app E10 — Edge case: a burst of badly signed requests is cut off, the warning time written once
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app E10 Burst of bad requests
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    When 61 Slack commands signed with a wrong secret arrive at my firm's address within a minute
    Then the inbound answer is 429
    And my firm's Slack app has a failed check at the start of the burst
    And no connection has capture activity

  # slack-firm-owned-app E11 — Edge case: two firms in one workspace, each with its own app: only the addressed firm saves
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app E11 Two firms, one workspace
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack knows the workspace's users
    And Beta Partners has its own Slack app and a Slack connection in workspace "T0ALPHA" with capture on
    When Raj types "/caphive note Rhea Family Trust: wants Q3 statement early"
    Then Raj is told privately "Saved to Rhea Family Trust as a note dated"
    And "Rhea Family Trust" has 1 note by "Raj" tagged "slack" saying "wants Q3 statement early"
    And Beta Partners' Slack connection has no capture activity

  # slack-firm-owned-app X8 — Error case: a bad signature at the firm's address is refused and flagged
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app X8 Bad signature
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    When a Slack command signed with a wrong secret arrives at my firm's address
    Then the inbound answer is 401
    And my firm's Slack app has a failed check
    And no connection has capture activity

  # slack-firm-owned-app X9 — Error case: another firm's secret doesn't open this firm's address
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app X9 Other firm's secret
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Beta Partners has its own Slack app and a Slack connection in workspace "T0ALPHA" with capture on
    When a Slack command signed with Beta Partners' secret arrives at my firm's address
    Then the inbound answer is 401
    And no connection has capture activity

  # slack-firm-owned-app X10 — Error case: an address that belongs to no firm is not found, and nothing is logged
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app X10 Unknown address
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    When a Slack command arrives at an address that belongs to no firm
    Then the inbound answer is 404
    And no connection has capture activity
    And no Slack app has a check time

  # slack-firm-owned-app X11 — Error case: the address without a firm part, or a stale request, is refused
  @integration_stubs @rack_test
  Scenario: slack-firm-owned-app X11 No address or stale
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    When a Slack command signed with my firm's secret arrives without a firm address
    Then the inbound answer is 401
    When a Slack command signed with my firm's secret 6 minutes ago arrives at my firm's address
    Then the inbound answer is 401
    And no connection has capture activity

  # slack-firm-owned-app X13 — Error case: the existing capture refusals still apply at the firm's address
  @integration_stubs @rack_test
  Scenario Outline: slack-firm-owned-app X13 Capture refused at the firm's address (<case>)
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0ALPHA" with capture on
    And Slack knows the workspace's users
    And for Slack capture, <case>
    When Raj types "/caphive note Rhea Family Trust: hello" from workspace "<workspace>"
    Then Raj is told privately "<message>"
    And "Rhea Family Trust" has no notes

    Examples:
      | case                             | workspace | message                                                                                                                       |
      | nothing changed                  | T0OTHER   | This Slack workspace isn't connected to CapHive.                                                                              |
      | capture is switched off          | T0ALPHA   | Saving from Slack isn't switched on for this workspace. Ask a CapHive company admin to switch it on in Settings › Integrations. |
      | the connection needs attention   | T0ALPHA   | CapHive's Slack connection needs attention. Ask a CapHive company admin to check Settings › Integrations.                      |
      | the firm's integrations are off  | T0ALPHA   | CapHive integrations are switched off for your firm.                                                                          |
