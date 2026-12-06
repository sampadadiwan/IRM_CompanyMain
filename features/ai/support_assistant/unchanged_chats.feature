# add-support-assistant — every other chat is unchanged (H33, E37): answered inline in the request, no
# request id, no live stream, no version line, no answer check and no read log. The LP chat's own
# features (features/ai/lp_assistant/*) run unchanged as the wider guard.
@rack_test @support_assistant
Feature: Other chats are unchanged by the Support Assistant

  Background:
    Given "Priya Sharma" is a fund manager at "Golden Angels" with the fund "Golden Angels Fund I"
    And Golden Angels has the "PortfolioAssistantAgent" agent "Portfolio Assistant" with chat on

  # H33 — Happy path: another agent's window answers inline as before
  Scenario: Another agent answers inline
    Given the model will answer "Valuations rose. See app/packs/funds/x.rb for `the_rule`."
    When Priya opens the window on "Golden Angels Fund I"
    Then the window's question box has no request id
    When Priya asks in the window "How are valuations?"
    Then the window shows the question "How are valuations?" and the answer "Valuations rose. See app/packs/funds/x.rb"
    And the window's answer has no version line
    And nothing was written to the Support Assistant read log

  # E38 — Edge case: the Assistants page answers as before, with nothing written to the read log
  Scenario: Assistants page unchanged
    Given the assistant answers:
      """
      Three LPs are overdue on Call 3.
      """
    And live updates are recorded
    When Priya opens the Specific Fund Assistant for "Golden Angels Fund I"
    And Priya asks the assistant "Which LPs are overdue on Call 3?"
    Then the response adds the question "Which LPs are overdue on Call 3?" with "Thinking…" under it
    And nothing was written to the Support Assistant read log

  # H34 — Happy path: an investor on WhatsApp is answered by the investment assistant as before
  Scenario: LP WhatsApp unchanged
    Given the investor is chatting with the investment assistant about the fund "One (INR)"
    And the assistant will answer "Your NAV is ₹10."
    When the investor sends "What is my NAV?" on WhatsApp
    Then the investor receives the text "Your NAV is ₹10."
    And the assistant receives "What is my NAV?"
    And nothing was written to the Support Assistant read log
