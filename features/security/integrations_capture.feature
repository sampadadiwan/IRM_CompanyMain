@integrations @security @notification
Feature: Capture into CapHive — isolation and access
  Worked examples: openspec/changes/slack-capture/business-rules.md (X5, X10–X13, X16)

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah;email=meera@alphacap.com" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the capture people are set up
    And my entity has a Test messenger connection to workspace "T0ALPHA" with capture on

  # X5 — Error case: two firms connected to one workspace — nothing is saved
  @security @integration_stubs @rack_test
  Scenario: X5 Two firms share a workspace
    Given Beta Partners also has a Test messenger connection to workspace "T0ALPHA" with capture on
    When "U0RAJ" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "This Test messenger workspace is connected to more than one CapHive firm, so CapHive can't tell where to save. Ask CapHive support."
    And "Rhea Family Trust" has no notes

  # X10 — Error case: a user of another firm in Alpha's workspace
  @security @integration_stubs @rack_test
  Scenario: X10 User of another firm
    When "U0BO" captures a note on "Rhea Family Trust" with text "hello"
    Then the sender is told "Your Test messenger email (bo@betapartners.com) doesn't match an active CapHive user at Alpha Capital."
    And no note was created in either firm

  # X11 — Error case: an investor Raj can't access, named by id
  @security @integration_stubs @rack_test
  Scenario: X11 Inaccessible investor
    When "U0RAJ" captures a note on investor id of "Nadia Holdings" with text "hello"
    Then the sender is told "You don't have access to that investor in CapHive."
    And "Nadia Holdings" has no notes

  # X12 — Error case: another firm's investor, named by id
  @security @integration_stubs @rack_test
  Scenario: X12 Other firm's investor
    When "U0RAJ" captures a note on investor id of "Orion Pension" with text "hello"
    Then the sender is told "You don't have access to that investor in CapHive."
    And "Orion Pension" has no notes

  # X13 — Error case: a non-admin can't switch capture
  @security @integration_stubs @rack_test
  Scenario: X13 Non-admin switches capture
    Given capture is switched off for "Test messenger · ops"
    When Raj signs in and posts the capture switch on for "Test messenger · ops"
    Then capture is off for "Test messenger · ops"

  # X16 — Error case: a Slack request signed with the wrong secret
  @security @integration_stubs @rack_test
  Scenario: X16 Slack signature mismatch
    Given my entity has a Slack connection to "#fund-ops" in workspace "T0SLACK" with capture on
    When a Slack command is signed with a wrong secret
    Then the inbound answer is 401
