# add-jarvis-slow-brain phases 2-3 — the panel in a real browser: a typed why question makes the Deep dive card appear, Dig deeper and Cancel work
# from the card, and a how-do-I tool call draws the guide card. The browser runs the real panel script against the scripted stand-in for Gemini;
# the model behind the deep run is the Support Assistant's script. (The full card design, Ready answers and spoken delivery are phase 5.)
@jarvis @support_assistant @ai @javascript
Feature: Jarvis deep dive card in the panel

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera opens the dashboard
    And Meera starts Jarvis in the panel

  # H328 — Happy path: a typed why question draws the offer card; Dig deeper runs it and the card says it finished
  Scenario: Offer, then Dig deeper
    Given the fake Gemini will reply:
      """
      [{"spoken": "I'm checking what I can see."}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera types "Why is Kotak's fee different?" and presses Enter
    Then the panel shows a Deep dive card in the state "offered"
    When Meera clicks Dig deeper in the panel
    Then the panel shows a Deep dive card in the state "done"

  # H329 — Happy path: while the run waits the card shows a progress bar and Cancel; Cancel says nothing was saved
  Scenario: Cancel from the card
    Given deep runs wait in the queue until a step performs them
    And the fake Gemini will reply:
      """
      [{"spoken": "I'm checking what I can see."}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera types "Why is Kotak's fee different?" and presses Enter
    And Meera clicks Dig deeper in the panel
    Then the panel shows a Deep dive card in the state "queued"
    When Meera clicks Cancel in the panel
    Then the panel shows a Deep dive card in the state "cancelled"
    And the panel card says "Cancelled — nothing was saved"

  # E393 — Edge case: a how-do-I tool call draws the guide card with its steps and the link
  Scenario: Guide card in the panel
    Given the fake Gemini will reply:
      """
      [{"toolCall": {"id": "g1", "name": "search_user_guides", "args": {"keywords": "reissue call notice"}}},
       {"turnComplete": true},
       {"spoken": "The first step is on screen."}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera types "How do I reissue a call notice?" and presses Enter
    Then the panel shows a guide card with the link "Open the guide ›"
