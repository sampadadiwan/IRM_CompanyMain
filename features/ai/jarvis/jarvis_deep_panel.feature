# add-jarvis-slow-brain phase 5 (delivery) — the deep answer in the panel, in a real browser: the card with its figure tiles, checked points and
# verdict; the verbatim read-only turn to the (scripted) Live model with the points lit as it is read; Ready answers with the launcher badge; Play
# with the browser's own voice; the failure card. Worked examples: openspec/changes/add-jarvis-slow-brain/business-rules.md § 5
# (H318, H319, E367-E369, X325). The run is queued by the panel's own Dig deeper click and finished by a step (no model is called);
# Gemini is the scripted client (app/javascript/jarvis_test/fake_live_client.js), nothing is sent anywhere.
@jarvis @support_assistant @ai @javascript
Feature: Jarvis deep answer in the panel

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And canned draft K1
    And the evidence check says every point is supported

  # H318 — Happy path: the card shows the checked figures, points and verdict; Jarvis is asked to read the Spoken text exactly, and the points light up in order
  Scenario: Read as written
    Given Meera opens the dashboard
    And Meera starts Jarvis in the panel
    And deep runs wait in the queue until a step performs them
    And the fake Gemini will reply:
      """
      [{"spoken": "I'm checking what I can see."}, {"audio": true}, {"turnComplete": true}]
      """
    When Meera types "Why is Kotak's fee different?" and presses Enter
    And Meera clicks Dig deeper in the panel
    Then the panel shows a Deep dive card in the state "queued"
    When the queued deep run finishes after 28 seconds with the checked draft
    Then the panel shows the answer card
    And the answer card has 4 figure tiles
    And the answer card shows the tile "Charged" reading "₹31,50,000.00" with "Checked: Ledger"
    And the answer card shows the tile "Rate" reading "2.25%" with "Checked: Side letter"
    And the answer card lists 4 key points
    And the answer card lists the key point "Rate is 2.25%, not the fund's 2%: side letter"
    And the answer card shows the verdict "Matches — side letter rate"
    And the fake Gemini was asked to read exactly the run's spoken text
    And the key points were lit in the order "1,2,3,4"
    And the card says the answer was read as written
    And the deep run is marked delivered

  # E367 — Edge case: with Speak answers off the card is shown and nothing is read or lit
  Scenario: Speak answers off
    Given Meera opens the dashboard
    And Meera starts Jarvis in the panel
    And Meera switches Speak answers off
    And deep runs wait in the queue until a step performs them
    And the fake Gemini will reply:
      """
      [{"spoken": "I'm checking what I can see."}, {"turnComplete": true}]
      """
    When Meera types "Why is Kotak's fee different?" and presses Enter
    And Meera clicks Dig deeper in the panel
    And the queued deep run finishes after 28 seconds with the checked draft
    Then the panel shows the answer card
    And the answer card lists 4 key points
    And the fake Gemini was asked to read nothing
    And no key point was lit

  # (same rule as the scenario above) — (checks) a point the evidence check could not support is not in the list; it sits under Could not check and is never lit
  Scenario: Unsupported point under Could not check
    Given the evidence check says point 3 is not supported
    And Meera opens the dashboard
    And Meera starts Jarvis in the panel
    And deep runs wait in the queue until a step performs them
    And the fake Gemini will reply:
      """
      [{"spoken": "I'm checking what I can see."}, {"turnComplete": true}]
      """
    When Meera types "Why is Kotak's fee different?" and presses Enter
    And Meera clicks Dig deeper in the panel
    And the queued deep run finishes after 28 seconds with the checked draft
    Then the panel shows the answer card
    And the answer card lists 3 key points
    And the answer card's "Could not check" section holds "A late-close adjustment was applied"
    And the key points were lit in the order "1,2,3"

  # H319 — Happy path: an answer that finished after the 30 second mark waits under Ready answers; opening it shows the card and clears the badge
  Scenario: Ready answer delivered later
    Given Meera has a deep run that finished 2 minutes ago with the checked draft
    And Meera opens the dashboard
    Then the launcher badge reads "1 answer ready"
    When Meera clicks Ready answers in the panel
    And Meera opens the ready answer "Why is the fee different?"
    Then the panel shows the answer card
    And the answer card has 4 figure tiles
    And the deep run is marked delivered
    And the launcher badge is gone

  # (same rule as the scenario above) — (live) a run still going when the 30 second mark passes finishes later: the panel shows a short line and the badge moves, no card is read out
  Scenario: Finished after the mark while the panel is open
    Given Meera opens the dashboard
    And Meera starts Jarvis in the panel
    And deep runs wait in the queue until a step performs them
    And the fake Gemini will reply:
      """
      [{"spoken": "I'm checking what I can see."}, {"turnComplete": true}]
      """
    When Meera types "Why is Kotak's fee different?" and presses Enter
    And Meera clicks Dig deeper in the panel
    And the queued deep run finishes after 2 minutes with the checked draft
    Then the panel card says "Your answer is ready"
    And the launcher badge reads "1 answer ready"
    And the fake Gemini was asked to read nothing
    And the deep run is not marked delivered

  # E368 — Edge case: no live session — Play speaks the Spoken text with the browser's own voice
  Scenario: Play without a session
    Given Meera has a deep run that finished 2 minutes ago with the checked draft
    And Meera opens the dashboard
    And the browser's speech is replaced by a recorder
    When Meera clicks Ready answers in the panel
    And Meera opens the ready answer "Why is the fee different?"
    And Meera clicks Play on the answer card
    Then the browser spoke the run's spoken text

  # E369 — Edge case: 25 ready runs, 7 of them older than 7 days — the list shows the newest 20 and costs two queries on deep runs
  Scenario: Ready list budget
    Given Meera has 25 ready deep runs, 7 of them finished 8 days ago
    And Meera opens the dashboard
    Then opening Ready answers ran at most 2 queries on deep runs
    And the Ready answers list shows 18 answers
    And the Ready answers list has no "Old question"

  # (same rule as the scenario above) — Edge case: more than 20 recent — the list stops at the newest 20
  Scenario: Ready list capped at 20
    Given Meera has 25 ready deep runs, 0 of them finished 8 days ago
    And Meera opens the dashboard
    When Meera clicks Ready answers in the panel
    Then the Ready answers list shows 20 answers

  # X325 — Error case: a run that failed is delivered as a failure card with a way to reach support, and is read out when the session is live
  Scenario: Failure delivered
    Given Meera opens the dashboard
    And Meera starts Jarvis in the panel
    And deep runs wait in the queue until a step performs them
    And the fake Gemini will reply:
      """
      [{"spoken": "I'm checking what I can see."}, {"turnComplete": true}]
      """
    When Meera types "Why is Kotak's fee different?" and presses Enter
    And Meera clicks Dig deeper in the panel
    And the queued deep run fails
    Then the panel shows the failure card with "Pass to CapHive support"
    And the fake Gemini was asked to read exactly "I couldn't finish looking into this. Please try again, or pass it to CapHive support."
    And the deep run is marked delivered
