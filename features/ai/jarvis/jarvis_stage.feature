# add-jarvis-wow phase 4 (card ⑧ Stage gate) — server side. Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 4
# (H411, E423, E424, X411; X409, X410 and X412 are in features/security/jarvis_wow_isolation.feature). The browser scenarios are
# @javascript (full screen page, "brief me" at Start, newest screen only), the rest @rack_test. Gemini is never called (scripted stand-in).
@jarvis @ai
Feature: Jarvis stage mode

  Background:
    Given "Priya Nair" is a GP user at "Demo Capital" with Jarvis on

  # D70 — Happy path (the server side of H411): an allowed firm opens the stage page, labelled as a demo firm, and a stage session is stored as such
  @rack_test
  Scenario: Allowed firm on stage
    Given CapHive has allowed Demo Capital on stage
    When Priya opens the stage page
    Then the stage page shows "Demo firm · Demo Capital"
    And the stage page draws the Jarvis panel with the surface "stage"
    When Priya starts a Jarvis session on the surface "stage"
    Then the Jarvis session is created
    And Priya's latest Jarvis session has the surface "stage"

  # D74 — Edge case: the surface defaults to the dashboard card, and a made-up surface is not stored
  @rack_test
  Scenario Outline: Other surfaces
    When Priya starts a Jarvis session on the surface "<posted>"
    Then the Jarvis session is created
    And Priya's latest Jarvis session has the surface "<stored>"

    Examples:
      | posted   | stored   |
      | floating | floating |
      | inline   | inline   |
      | wall     | inline   |

  # E424 — Edge case: allowing a firm on stage, and stopping it, are security events
  @rack_test
  Scenario: Allowed-on-stage is recorded
    Given Ravi is a CapHive super admin
    When Ravi saves "Allowed on stage" as on for "Demo Capital" in the admin entity form
    Then Demo Capital is allowed on stage
    And a "jarvis_stage_allowed" security event is recorded for "Demo Capital" with allowed "true"
    When Ravi saves "Allowed on stage" as off for "Demo Capital" in the admin entity form
    Then a "jarvis_stage_allowed" security event is recorded for "Demo Capital" with allowed "false"

  # (same rule as the scenario above) — the admin form draws the switch as the app's toggle
  @rack_test
  Scenario: The switch is a toggle
    Given Ravi is a CapHive super admin
    When Ravi opens the admin form for "Demo Capital"
    Then the admin form shows the stage switch as a toggle

  # H411 — Happy path: the stage opens full screen on the demo firm and, at Start, sends "brief me" and stores a stage session
  @javascript
  Scenario: Stage briefs at Start
    Given CapHive has allowed Demo Capital on stage
    When Priya opens the stage page
    Then the stage page shows "Demo firm · Demo Capital"
    And the stage has no sidebar and offers a full screen button
    When Priya presses Start on the stage
    Then the stage captions are at least 28 pixels tall
    And the fake Gemini received the text "Brief me"
    And Priya's latest Jarvis session has the surface "stage"

  # E423 — Edge case: only the latest screen is shown on stage: two tables, then a chart, leave the chart alone
  @javascript
  Scenario: Only the latest screen on stage
    Given CapHive has allowed Demo Capital on stage
    When Priya opens the stage page
    And Priya presses Start on the stage
    And Priya's sitting holds the lookup "fc_2" of four capital calls
    And the fake Gemini will reply:
      """
      [{"toolCall": {"id": "s1", "name": "show_table", "args": {"call_ref": "fc_2", "columns": ["capital_call", "called"], "title": "First table"}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s2", "name": "show_table", "args": {"call_ref": "fc_2", "columns": ["capital_call", "called"], "title": "Second table"}}},
       {"turnComplete": true},
       {"toolCall": {"id": "s3", "name": "show_chart", "args": {"call_ref": "fc_2", "kind": "bar", "x": "capital_call", "y": "called"}}},
       {"turnComplete": true},
       {"spoken": "Here is the chart."}, {"turnComplete": true}]
      """
    And Priya types "show the calls" in the stage question box
    Then the stage shows a chart and no table and no history

  # X411 — Edge case (owner, Dec 19, 2026: "All jarvis should work the same"; was "no navigation on stage"): stage is offered the same
  # tools as every other surface, and opening a record opens a new tab, so the stage itself stays where it is
  @rack_test
  Scenario: Navigation on stage opens a new tab
    Given CapHive has allowed Demo Capital on stage
    When Priya starts a Jarvis session on the surface "stage"
    Then the "stage" session is offered navigate_to and highlight
