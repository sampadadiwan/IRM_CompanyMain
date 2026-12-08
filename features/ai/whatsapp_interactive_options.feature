@whatsapp_interactive_options @ai @notification
Feature: WhatsApp choices are tap-to-choose buttons and lists
  As an investor chatting with the AI assistant on WhatsApp
  I want to choose an assistant or an offered option by tapping it
  So that I don't have to read numbered lists and type numbers

  # Worked examples: openspec/changes/whatsapp-interactive-options/design.md#worked-examples
  # Spec: openspec/changes/whatsapp-interactive-options/specs/ai/whatsapp-agent-chat/spec.md

  # ── Phase 1: the assistant menu ────────────────────────────────────────────────────────
  # The fund menu was removed (whatsapp-assistant-flow W5): the LP Assistant answers across all of the
  # investor's funds with a fund manager, as on the web. The list behaviours it covered are now covered
  # by the menu of fund managers, which uses the same choice set.

  # H5 — Happy path: the fund manager has both assistants, but Platform support is now the Support Assistant,
  # for the fund manager's own team only (add-support-assistant X11): an investor is offered just the
  # investment assistant, so it is picked without a menu and its welcome follows
  Scenario: The investor gets the investment assistant straight away
    Given a WhatsApp investor with access to these funds:
      | Fund 1 (INR)      |
      | Growth Fund (USD) |
    And the fund manager has an investment assistant on WhatsApp
    And the fund manager has a platform support assistant on WhatsApp
    When the investor sends "hi" on WhatsApp
    Then the investor receives the buttons:
      | My commitments   |
      | Payments due     |
      | Latest statement |

  # H1 — Happy path: four fund managers are offered as a list; tapping one picks its assistant
  Scenario: The investor taps a fund manager in the list
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital  |
      | Beta Partners  |
      | Gamma Ventures |
      | Delta Advisors |
    When the investor sends "hi" on WhatsApp
    Then the investor receives a list "Choose" whose row titles are all different
    When the investor taps "Beta Partners" in the list
    Then the investor is chatting with the investment assistant of "Beta Partners"

  # E4 — Edge case: a name longer than 24 characters is shortened with "…" and shown in full as the
  # row's description
  Scenario: A long fund manager name is shortened in the list, with the full name underneath
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital                     |
      | Beta Partners                     |
      | Gamma Ventures                    |
      | Domestic Opportunities Advisors   |
    When the investor sends "hi" on WhatsApp
    Then the investor receives a list "Choose" with these rows:
      | title                   | description                     |
      | Alpha Capital           |                                 |
      | Beta Partners           |                                 |
      | Domestic Opportunities… | Domestic Opportunities Advisors |
      | Gamma Ventures          |                                 |

  # E5 — Edge case: two names that shorten to the same 24 characters get different titles
  Scenario: Fund manager names that shorten alike get different titles
    Given a WhatsApp investor with funds at these fund managers:
      | Growth Capital Advisors Series A |
      | Growth Capital Advisors Series B |
      | Alpha Capital                    |
      | Beta Partners                    |
    When the investor sends "hi" on WhatsApp
    Then the investor receives a list "Choose" whose row titles are all different

  # E1 — Edge case: typing a number still selects that row of the list (rows are in name order)
  Scenario: The investor types a fund manager's number
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital  |
      | Beta Partners  |
      | Gamma Ventures |
      | Delta Advisors |
    When the investor sends "hi" on WhatsApp
    And the investor sends "2" on WhatsApp
    Then the investor is chatting with the investment assistant of "Beta Partners"

  # E2 — Edge case: typing a fund manager's full name, in any case, selects it
  Scenario: The investor types a fund manager's name
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital  |
      | Beta Partners  |
      | Gamma Ventures |
      | Delta Advisors |
    When the investor sends "hi" on WhatsApp
    And the investor sends "gamma ventures" on WhatsApp
    Then the investor is chatting with the investment assistant of "Gamma Ventures"

  # E10 — Edge case: a list reply whose message has no text is read from the reply's title
  Scenario: A tap that arrives without message text
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital  |
      | Beta Partners  |
      | Gamma Ventures |
      | Delta Advisors |
    When the investor sends "hi" on WhatsApp
    And the investor taps "Delta Advisors" in the list, with no text in the message
    Then the investor is chatting with the investment assistant of "Delta Advisors"

  # E3 — Edge case: more than 10 choices do not fit a WhatsApp list, so they go out as numbered text
  Scenario: Eleven fund managers fall back to numbered text
    Given a WhatsApp investor with funds at 11 fund managers
    When the investor sends "hi" on WhatsApp
    Then the investor receives a text with the numbered fund managers 1 to 11, ending "Reply with the number."

  # X1 — Error case: WATI refuses the list, so the same choices go out as numbered text and the
  # refusal is logged
  Scenario: WATI refuses the list
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital  |
      | Beta Partners  |
      | Gamma Ventures |
      | Delta Advisors |
    And WATI refuses interactive messages
    When the investor sends "hi" on WhatsApp
    Then the investor receives a text starting "Hi Priya 👋" with the numbered choices, ending "Reply with the number."
    And a refused interactive message is logged

  # ── Phase 2: choices offered by the assistant ────────────────────────────────────────────

  # H2 — Happy path: an answer ending with three options sends the answer with three reply
  # buttons, in the offered order
  Scenario: Three options become reply buttons
    Given the investor is chatting with the investment assistant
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
    Given the investor is chatting with the investment assistant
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
    Given the investor is chatting with the investment assistant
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
    Given the investor is chatting with the investment assistant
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
    Given the investor is chatting with the investment assistant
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
    Given the investor is chatting with the investment assistant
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
    Given the investor is chatting with the investment assistant
    And the assistant will answer "Fund 1 has 2 distributions."
    When the investor taps the button "Distributions"
    Then the assistant receives "Distributions"
    And the investor receives the text "Fund 1 has 2 distributions."

  # E6 — Edge case: an Options section with a single bullet stays in the answer, sent as text
  Scenario: A single option stays in the answer text
    Given the investor is chatting with the investment assistant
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
      • Show capital calls for Fund 1
      """
    And no buttons or list were sent for that message

  # X2 — Error case: more than 10 options do not fit a list, so the whole answer goes as text
  Scenario: Eleven options stay in the answer text
    Given the investor is chatting with the investment assistant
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
