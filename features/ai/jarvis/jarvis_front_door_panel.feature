# add-jarvis-slow-brain phase 6 (task 6.5) — H320 in a real browser: front door Jarvis, the assistant icon is the Jarvis panel in typed mode and the
# text box has the focus. The rest of the front door rows are in jarvis_front_door.feature (in-process). Gemini is the scripted client.
@jarvis @support_assistant @ai @javascript
Feature: Jarvis front door in the panel

  # H320 — Happy path: front door Jarvis, the assistant icon is the Jarvis panel in typed mode, the text box has the focus, and the
  # Support Assistant's own window (S, the "+" menu, the bubble) is no longer offered; "Earlier conversations" opens its transcripts
  Scenario: Front door Jarvis
    Given "Quinn Lee" is a GP user at "Quiet Capital" with voice on, the front door Jarvis and a Gemini key
    When Quinn opens the dashboard page
    Then the page has the Jarvis panel in typed mode
    And the page has an "Earlier conversations" link
    And the page offers no Support Assistant menu entry or Need help bubble
    When Quinn starts Jarvis in the panel
    Then the text box has the focus
