# add-jarvis-slow-brain phase 5 (delivery) — what must never reach the voice model or run in the page. These two need a real browser, which a
# scenario cannot have beside the @rack_test tag the rest of jarvis_slow_brain_isolation.feature carries (the later tag wins), so they live in their
# own file. Worked examples: business-rules.md § 5 (X323, X331).
@jarvis @support_assistant @ai @javascript
Feature: Jarvis deep answer delivery isolation

  # X323 — Error case: the voice model is given the filtered Spoken text and nothing else of the run, whatever the model read in the code
  Scenario: Voice model gets only the script
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And canned draft K1
    And the draft has "With a small late-close adjustment" replaced by "(read_code app/models/fee_calculator.rb, FeeCalculator#rate) With a small late-close adjustment"
    And the draft has "- The charged amount matches the ledger [c5]" replaced by "- Set in FeeCalculator#rate (app/models/fee.rb) [c5]"
    And the evidence check says every point is supported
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
    And nothing but the run's spoken text was sent to the fake Gemini about the answer

  # X331 — Error case: HTML in a key point never runs: the answer filter drops the tag, and the card would escape it if it got through
  Scenario: HTML in a key point
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And canned draft K1
    And the draft has "- The charged amount matches the ledger [c5]" replaced by "- <img src=x onerror=alert(1)> rate 2.25% [c5]"
    And the evidence check says every point is supported
    And Meera opens the dashboard
    And alerts in the page are counted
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
    And the answer card shows "rate 2.25%" with no image
    And no alert was shown
    And the card markup shows a key point holding "<img src=x onerror=alert(1)> rate 2.25%" as escaped text
