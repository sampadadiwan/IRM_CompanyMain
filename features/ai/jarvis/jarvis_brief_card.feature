# Jarvis "Brief me" card (docs/modules/ai/jarvis/jarvis_brief_me_design.md). JarvisBrief.for is stubbed with a fixture: these scenarios
# test the card, the read_briefing wiring (spoken hash to the model, card to the deep slot, marker) and the PDF route, not the data queries.
# Gemini is never called: read_briefing goes through the real tool-call endpoint.
@jarvis @ai @rack_test
Feature: Jarvis brief card

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"

  Scenario: Brief me this week shows the card and tells the model only the spoken hash
    Given the brief of Demo Capital is busy
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing with window "week" as "b1"
    Then the screen goes to the "deep" slot
    And the screen is not a deep run card
    And the model hears the spoken verdict "Two things need you today."
    And the model hears no card html
    And the brief was built for the window "week"
    And the card header says "Your brief · Demo Capital · this week"
    And the card shows the verdict "2 things need you today"
    And the card has a Needs you item "Call 5 is overdue" marked New
    And the card has a Coming up table with "KYC expires: Anil Kulkarni"
    And the card has 3 Ask next chips
    And the Ask next chip "Who hasn't paid Call 5?" carries its question
    And the card escapes the chip text
    And the card has a Download PDF link
    And Meera's briefing marker is "18/12/2026 08:31"

  Scenario: Brief me since the last update uses the other window and still marks it heard
    Given the brief of Demo Capital is busy
    And Meera last heard a briefing at "17/12/2026 18:05"
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing with window "last_brief" as "b1"
    Then the brief was built for the window "last_brief"
    And the card header says "Your brief · Demo Capital · since your last brief, 18 Dec 2026 18:20"
    And Meera's briefing marker is "18/12/2026 08:31"

  Scenario: Reading twice still gives a brief
    Given the brief of Demo Capital is busy
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing as "b1" and the card is kept
    And Jarvis calls read_briefing as "b2" and the card is kept
    Then the model hears the spoken verdict "Two things need you today."
    And the card has 3 Ask next chips

  Scenario: An empty brief says All clear
    Given the brief of Demo Capital is empty
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing as "b1" and the card is kept
    Then the card says All clear
    And the briefing answer is "All clear this week. Nothing needs the user."
    And Meera's briefing marker is "18/12/2026 08:31"

  Scenario: Another window is refused
    Given the brief of Demo Capital is busy
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing with window "month" as "b1"
    Then the read was refused as "window must be week or last_brief"

  Scenario: The PDF is an attachment and does not mark the brief heard
    Given the brief of Demo Capital is busy
    And Meera last heard a briefing at "17/12/2026 18:05"
    When Meera downloads the brief PDF
    Then the PDF comes back as an attachment
    And the PDF asked for the window "last_brief"
    And the PDF did not move Meera's marker

  # Regression (staging, Dec 19, 2026): the server had no Chrome, and the download was a bare 500 page
  Scenario: The PDF cannot be made, so the user is told and the developers get the error
    Given the brief of Demo Capital is busy
    And the server has no Chrome
    When Meera downloads the brief PDF
    Then the user is sent back with "The PDF could not be made. Please try again in a few minutes."
    And the developers are told about the missing browser

  Scenario: An unknown window on the PDF falls back to this week
    Given the brief of Demo Capital is busy
    When Meera downloads the brief PDF of another window
    Then the PDF asked for the window "week"

  Scenario: Another user cannot read Meera's session
    Given the brief of Demo Capital is busy
    And Meera last heard a briefing at "17/12/2026 18:05"
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Arjun posts a read_briefing for Meera's session
    Then the request is refused as not found
