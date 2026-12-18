# add-jarvis-wow phase 4 (card ⑧ Stage gate) — server side. Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 4
# (H411, E424; X409, X410 and X412 are in features/security/jarvis_wow_isolation.feature). The browser parts of H411 and E423 (the
# panel full screen, newest screen only) are @javascript and live with the panel work. X411 (no navigation on stage) needs the
# navigate_to tool, which is built in phase 5.
@jarvis @ai @rack_test
Feature: Jarvis stage mode

  Background:
    Given "Priya Nair" is a GP user at "Demo Capital" with Jarvis on

  # H411 (server side) — Happy path: an allowed firm opens the stage page, labelled as a demo firm, and a stage session is stored as such
  Scenario: Allowed firm on stage
    Given CapHive has allowed Demo Capital on stage
    When Priya opens the stage page
    Then the stage page shows "Demo firm · Demo Capital"
    And the stage page draws the Jarvis panel with the surface "stage"
    When Priya starts a Jarvis session on the surface "stage"
    Then the Jarvis session is created
    And Priya's latest Jarvis session has the surface "stage"

  # D74 — Edge case: the surface defaults to the dashboard card, and a made-up surface is not stored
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
  Scenario: Allowed-on-stage is recorded
    Given Ravi is a CapHive super admin
    When Ravi saves "Allowed on stage" as on for "Demo Capital" in the admin entity form
    Then Demo Capital is allowed on stage
    And a "jarvis_stage_allowed" security event is recorded for "Demo Capital" with allowed "true"
    When Ravi saves "Allowed on stage" as off for "Demo Capital" in the admin entity form
    Then a "jarvis_stage_allowed" security event is recorded for "Demo Capital" with allowed "false"

  # E424 — the admin form draws the switch as the app's toggle
  Scenario: The switch is a toggle
    Given Ravi is a CapHive super admin
    When Ravi opens the admin form for "Demo Capital"
    Then the admin form shows the stage switch as a toggle
