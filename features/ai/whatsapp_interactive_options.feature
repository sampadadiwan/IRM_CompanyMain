@whatsapp_interactive_options
Feature: WhatsApp choices are tap-to-choose buttons and lists
  As an investor chatting with the AI assistant on WhatsApp
  I want to choose an assistant, a fund or an offered option by tapping it
  So that I don't have to read numbered lists and type numbers

  # Worked examples: openspec/changes/whatsapp-interactive-options/design.md#worked-examples
  # Spec: openspec/changes/whatsapp-interactive-options/specs/ai/whatsapp-agent-chat/spec.md

  # ── Phase 1: the assistant and fund menus ─────────────────────────────────────────────────

  # H5 — Happy path: with two assistants, the menu is two reply buttons; tapping
  # "Investment queries" picks the LP assistant and the fund list follows
  Scenario: The investor taps the investment assistant
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)      |
      | One (INR)         |
      | Growth Fund (USD) |
      | Test Fund II (INR) |
    And the fund manager has an investment assistant on WhatsApp
    And the fund manager has a platform support assistant on WhatsApp
    When the investor sends "hi" on WhatsApp
    Then the investor receives the buttons:
      | Investment queries |
      | Platform support   |
    And the buttons' message says "Hi Priya! How can I help you today?"
    When the investor taps the button "Investment queries"
    Then the investor receives a list "Choose fund" with these rows:
      | title              | description |
      | Fund 1 (INR)       |             |
      | One (INR)          |             |
      | Growth Fund (USD)  |             |
      | Test Fund II (INR) |             |

  # H1 — Happy path: six funds are offered as a list; tapping "One (INR)" selects that fund
  Scenario: The investor taps a fund in the list
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)                      |
      | One (INR)                         |
      | Growth Fund (USD)                 |
      | Domestic Opportunities Fund (INR) |
      | Test Fund II (INR)                |
      | New Test Fund (USD)               |
    And the fund manager has an investment assistant on WhatsApp
    When the investor sends "show me my funds" on WhatsApp
    Then the investor receives a list "Choose fund" whose row titles are all different
    When the investor taps "One (INR)" in the list
    Then the investor receives the text "Great! I'll answer your questions about *One (INR)*. What would you like to know?"
    And the investor's WhatsApp questions are about the fund "One (INR)"

  # E4 — Edge case: a fund name longer than 24 characters is shortened with "…" and shown in
  # full as the row's description
  Scenario: A long fund name is shortened in the list, with the full name underneath
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)                      |
      | One (INR)                         |
      | Growth Fund (USD)                 |
      | Domestic Opportunities Fund (INR) |
    And the fund manager has an investment assistant on WhatsApp
    When the investor sends "show me my funds" on WhatsApp
    Then the investor receives a list "Choose fund" with these rows:
      | title                   | description                       |
      | Fund 1 (INR)            |                                   |
      | One (INR)               |                                   |
      | Growth Fund (USD)       |                                   |
      | Domestic Opportunities… | Domestic Opportunities Fund (INR) |

  # E5 — Edge case: two fund names that shorten to the same 24 characters get different titles
  Scenario: Fund names that shorten alike get different titles
    Given a WhatsApp investor with access to these funds:
      | Growth Fund Series A Class 1 (INR) |
      | Growth Fund Series A Class 2 (INR) |
      | One (INR)                          |
      | Fund 1 (INR)                       |
    And the fund manager has an investment assistant on WhatsApp
    When the investor sends "show me my funds" on WhatsApp
    Then the investor receives a list "Choose fund" whose row titles are all different

  # E1 — Edge case: typing a number still selects that row of the fund list
  Scenario: The investor types a fund number
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)       |
      | One (INR)          |
      | Growth Fund (USD)  |
      | Test Fund II (INR) |
    And the fund manager has an investment assistant on WhatsApp
    When the investor sends "show me my funds" on WhatsApp
    And the investor sends "2" on WhatsApp
    Then the investor's WhatsApp questions are about the fund in row 2 of the list

  # E2 — Edge case: typing a fund's full name, in any case, selects it
  Scenario: The investor types a fund name
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)       |
      | One (INR)          |
      | Growth Fund (USD)  |
      | Test Fund II (INR) |
    And the fund manager has an investment assistant on WhatsApp
    When the investor sends "show me my funds" on WhatsApp
    And the investor sends "one (inr)" on WhatsApp
    Then the investor receives the text "Great! I'll answer your questions about *One (INR)*. What would you like to know?"
    And the investor's WhatsApp questions are about the fund "One (INR)"

  # E10 — Edge case: a list reply whose message has no text is read from the reply's title
  Scenario: A tap that arrives without message text
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)       |
      | One (INR)          |
      | Growth Fund (USD)  |
      | Test Fund II (INR) |
    And the fund manager has an investment assistant on WhatsApp
    When the investor sends "show me my funds" on WhatsApp
    And the investor taps "One (INR)" in the list, with no text in the message
    Then the investor's WhatsApp questions are about the fund "One (INR)"

  # E3 — Edge case: more than 10 funds do not fit a WhatsApp list, so they go out as numbered text
  Scenario: Eleven funds fall back to numbered text
    Given a WhatsApp investor with access to 11 funds
    And the fund manager has an investment assistant on WhatsApp
    When the investor sends "show me my funds" on WhatsApp
    Then the investor receives a text with the numbered funds 1 to 11, ending "Reply with the number."

  # X1 — Error case: WATI refuses the list, so the same funds go out as numbered text and the
  # refusal is logged
  Scenario: WATI refuses the fund list
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)       |
      | One (INR)          |
      | Growth Fund (USD)  |
      | Test Fund II (INR) |
    And the fund manager has an investment assistant on WhatsApp
    And WATI refuses interactive messages
    When the investor sends "show me my funds" on WhatsApp
    Then the investor receives a text starting "Which fund would you like to query?" with the numbered funds, ending "Reply with the number."
    And a refused interactive message is logged

  # ── Phase 2: choices offered by the assistant ────────────────────────────────────────────

  # H2 — Happy path: an answer ending with three options sends the answer with three reply
  # buttons, in the offered order
  Scenario: Three options become reply buttons
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      What would you like to see?

      ## Options
      - Capital calls
      - Distributions
      - Statement
      """
    When the investor sends "what can you show me?" on WhatsApp
    Then the investor receives the buttons:
      | Capital calls |
      | Distributions |
      | Statement     |

  # H3 — Happy path: the Options section is taken out of the answer text; the rest of the answer
  # is the buttons' message
  Scenario: The Options section is not sent as text
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      Fund 1 has 3 capital calls and 2 distributions.

      ## Options
      - Show capital calls for Fund 1
      - Show distributions for Fund 1
      """
    When the investor sends "what can you show me?" on WhatsApp
    Then the buttons' message is:
      """
      Fund 1 has 3 capital calls and 2 distributions.
      """
    And the investor receives the buttons:
      | Show capital calls… |
      | Show distributions… |

  # H4 — Happy path: tapping an offered option sends it to the assistant as the investor's message
  Scenario: The investor taps an offered option
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      What would you like to see?

      ## Options
      - Show capital calls
      - Show distributions
      """
    When the investor sends "what can you show me?" on WhatsApp
    And the investor taps the button "Show capital calls"
    Then the assistant receives "Show capital calls"

  # E9 — Edge case: a tapped title that was shortened still reaches the assistant as the full option
  Scenario: A shortened option reaches the assistant in full
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      Fund 1 has 3 capital calls and 2 distributions.

      ## Options
      - Show capital calls for Fund 1
      - Show distributions for Fund 1
      """
    When the investor sends "what can you show me?" on WhatsApp
    And the investor taps the button "Show distributions…"
    Then the assistant receives "Show distributions for Fund 1"

  # E7 — Edge case: typing an offered option's number sends that option in full
  Scenario: The investor types an option number
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      What would you like to see?

      ## Options
      - Show capital calls for Fund 1
      - Show distributions for Fund 1
      """
    When the investor sends "what can you show me?" on WhatsApp
    And the investor sends "2" on WhatsApp
    Then the assistant receives "Show distributions for Fund 1"

  # E8 — Edge case: a different question is sent as typed, and the offered options are forgotten,
  # so a later "1" is just "1"
  Scenario: The investor asks something else instead of choosing
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      What would you like to see?

      ## Options
      - Show capital calls for Fund 1
      - Show distributions for Fund 1
      """
    When the investor sends "what can you show me?" on WhatsApp
    And the assistant will answer "Your IRR is 14.2%."
    And the investor sends "what is my IRR?" on WhatsApp
    Then the assistant receives "what is my IRR?"
    When the investor sends "1" on WhatsApp
    Then the assistant receives "1"

  # X3 — Error case: a tap on an old message's button, with no options pending, is treated as a
  # normal question
  Scenario: A tap on an old button is a normal question
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer "Fund 1 has 2 distributions."
    When the investor taps the button "Distributions"
    Then the assistant receives "Distributions"
    And the investor receives the text "Fund 1 has 2 distributions."

  # E6 — Edge case: an Options section with a single bullet stays in the answer, sent as text
  Scenario: A single option stays in the answer text
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      Fund 1 has 3 capital calls.

      ## Options
      - Show capital calls for Fund 1
      """
    When the investor sends "what can you show me?" on WhatsApp
    Then the investor receives the text:
      """
      Fund 1 has 3 capital calls.

      *Options*
      - Show capital calls for Fund 1
      """
    And no buttons or list were sent for that message

  # X2 — Error case: more than 10 options do not fit a list, so the whole answer goes as text
  Scenario: Eleven options stay in the answer text
    Given the investor is chatting with the investment assistant about the fund "Fund 1 (INR)"
    And the assistant will answer:
      """
      Pick a quarter.

      ## Options
      - Q1 2024
      - Q2 2024
      - Q3 2024
      - Q4 2024
      - Q1 2025
      - Q2 2025
      - Q3 2025
      - Q4 2025
      - Q1 2026
      - Q2 2026
      - Q3 2026
      """
    When the investor sends "show my statement" on WhatsApp
    Then no buttons or list were sent for that message

  # E11 — Edge case: only the WhatsApp chat's prompt gets the Options rule; the web chat's does not
  Scenario: The web chat prompt is unchanged
    Given a platform support assistant and one of its users
    When the assistant answers a question in the "web" chat
    Then its prompt does not have the WhatsApp options rule
    When the assistant answers a question in the "whatsapp" chat
    Then its prompt has the WhatsApp options rule
