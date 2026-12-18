# add-jarvis-wow — isolation and refusals gathered from every phase of the Wow change (decks, briefings, stage, navigation).
# Business rules: openspec/changes/add-jarvis-wow/business-rules.md — X407 and X408 (IC deck); rows for the other phases are added
# with those phases. The refusal is the app's standard one ("Access Denied" on the page the person lands on).
# Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis wow isolation

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And the clock reads "18/12/2026 10:00"
    And Meera has an IC deck built from those answers

  # X407 — Error case: nobody but the builder opens, changes or deletes a deck; firm admin and another firm included
  Scenario Outline: Another user's deck
    Given "<name>" is a Jarvis firm admin at "<firm>" with Jarvis on
    When <first> opens, updates and deletes Meera's deck by direct requests
    Then every one of those requests is refused and the deck is untouched

    Examples:
      | name         | firm          | first |
      | Arjun Mehta  | Demo Capital  | Arjun |
      | Kabir Rao    | Northwind     | Kabir |

  # X408 — Error case: a posted update can only change a slide's title, never the figures, the status or the owner
  Scenario: Figures can't be posted
    When Meera posts a title update that also names slide figures and a reviewed status
    Then only the title of slide 1 changed and the figures and status are as built

  # X409 — Error case: a firm CapHive has not allowed on stage cannot open the stage page, and no session starts
  Scenario: Real firm on stage
    Given "Kabir Rao" is a Jarvis firm admin at "Northwind" with Jarvis on
    When Kabir opens the stage page
    Then the stage page is refused with "Stage mode is for firms CapHive has allowed on stage."
    And Kabir has no Jarvis session

  # X410 — Error case: a hand-made request for a stage session is refused with the same message, and nothing is counted
  Scenario: Direct stage session
    Given "Kabir Rao" is a Jarvis firm admin at "Northwind" with Jarvis on
    When Kabir starts a Jarvis session on the surface "stage"
    Then the Jarvis request is refused with "Stage mode is for firms CapHive has allowed on stage."
    And Kabir has no Jarvis session

  # X412 — Error case: only a CapHive super admin sets the switch; a firm's own admin posting it changes nothing
  Scenario: Company admin can't allow stage
    Given "Arjun Mehta" is a Jarvis firm admin at "Demo Capital" with Jarvis on
    When Arjun posts "Allowed on stage" as on for "Demo Capital" in the admin entity form
    Then Demo Capital is not allowed on stage

  # X403 — Error case: another user's session cannot be dismissed into; it reads as not found and its marker stays
  Scenario: Dismiss someone else's
    Given "Arjun Mehta" is a Jarvis firm admin at "Demo Capital" with Jarvis on
    And the briefing day of Demo Capital has been noted
    When Meera posts a dismiss for Arjun's open session
    Then the request is refused as not found
    And Arjun's session marker is unchanged

  # X404 — Error case: events of another firm never reach the card, either way round
  Scenario: Other firm's events never shown
    Given "Kabir Rao" is a Jarvis firm admin at "Northwind" with Jarvis on
    And the briefing day of Demo Capital has been noted
    And Northwind has "Call 2" overdue and noted by the sweep
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing card lists "Call 4"
    And the briefing card does not list "Call 2"
    When Kabir opens the Jarvis panel
    Then the briefing card lists "Call 2"
    And the briefing card does not list "Call 4"
