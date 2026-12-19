# add-jarvis-wow phase 4 (design D66) — the chart grows as Jarvis names its points. The real panel script in a browser with the scripted
# stand-in for Gemini (test environment only). Business rules: business-rules.md § 4 (H412, E425, E426).
@jarvis @ai @javascript
Feature: Jarvis chart reveal

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera opens the dashboard
    And Meera starts Jarvis in the panel
    And Meera's sitting holds the lookup "fc_2" of four capital calls

  # H412 — Happy path: "Call 3 is the largest" shows bars 1 to 3 while bar 4 is still hidden
  Scenario: Point revealed when spoken
    Given the fake Gemini will reply:
      """
      [{"toolCall": {"id": "s1", "name": "show_chart", "args": {"call_ref": "fc_2", "kind": "bar", "x": "capital_call", "y": "called"}}},
       {"turnComplete": true},
       {"spoken": "Call 3 is the largest."}]
      """
    When Meera types "chart the calls" and presses Enter
    Then the chart shows 3 of 4 points
    And the chart shows 4 of 4 points

  # E425 — Edge case: nothing spoken names a point, so the timer finishes the chart by 6 seconds
  Scenario: Nothing spoken about the points
    Given the fake Gemini will reply:
      """
      [{"toolCall": {"id": "s1", "name": "show_chart", "args": {"call_ref": "fc_2", "kind": "bar", "x": "capital_call", "y": "called"}}},
       {"turnComplete": true},
       {"spoken": "Here is the chart."}, {"turnComplete": true}]
      """
    When Meera types "chart the calls" and presses Enter
    Then the chart shows 4 of 4 points within 6 seconds

  # E426 — Edge case: reduced motion, or Speak answers off, draws the chart whole at once (well before the 6 seconds a reveal takes)
  Scenario Outline: Reduced motion or voice off
    Given <setting>
    And the fake Gemini will reply:
      """
      [{"toolCall": {"id": "s1", "name": "show_chart", "args": {"call_ref": "fc_2", "kind": "bar", "x": "capital_call", "y": "called"}}},
       {"turnComplete": true}]
      """
    When Meera types "chart the calls" and presses Enter
    Then the chart shows 4 of 4 points within 1 seconds

    Examples:
      | setting                            |
      | the browser prefers reduced motion |
      | Speak answers is off               |
