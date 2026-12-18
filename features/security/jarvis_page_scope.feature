# add-jarvis-console "This page pill" — the toggle endpoint (PATCH /jarvis_sessions/:id/page_scope) and the start-of-session check.
# The limit is held by the server, so who may flip it and for which record is a security matter. Business rules: X140–X142.
@jarvis @ai @rack_test
Feature: Jarvis page limit isolation

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Demo Capital has the funds "Fund 1" and "One" with a portfolio investment each

  # X140 — Error case: another user's session is not found, and its limit is untouched
  Scenario: Another user's session
    Given "Arjun Rao" also works at "Demo Capital" and has an open Jarvis session
    And Arjun's session is limited to the fund "Fund 1"
    When Meera switches Arjun's page limit off
    Then Jarvis answers 404
    And Arjun's page limit is still on

  # X141 — Error case: a closed session is gone, and the limit is not changed
  Scenario: Closed session
    Given Meera starts Jarvis from the page of the fund "Fund 1"
    And Meera ends Jarvis
    When Meera switches "This page" off
    Then Jarvis answers 410

  # X142 — Error case: a record the user may not see at session start gives no limit and no pill, and the toggle has nothing to turn on
  Scenario: Record the user cannot see
    Given "Other Capital" has the fund "Hidden Fund"
    When Meera starts Jarvis claiming to be on the other firm's fund
    Then Jarvis answers 201
    And the session has no page limit
    When Meera switches "This page" on
    Then Jarvis answers 422
