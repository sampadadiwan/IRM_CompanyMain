@whatsapp_conversations @ai
Feature: A fund manager reads investors' WhatsApp conversations with their LP Assistant
  As a company admin of a fund manager
  I want to read what investors asked our assistant on WhatsApp, and what it answered
  So that I can check the answers and follow up — without seeing what they asked other fund managers

  # Worked examples: openspec/changes/whatsapp-assistant-trust/design.md#worked-examples
  # (H = happy path, E = edge case, X = error case). Code comments name the same IDs.

  Background:
    Given Alpha Capital's LP Assistant has a WhatsApp conversation with Priya of "Kumar Family Office":
      | user         | How many funds am I invested in?                                                |            |
      | whatsapp_out | Hi Priya 👋 Which fund manager is your question about? • *Alpha Capital* • *Beta Partners* | agent_menu |
      | whatsapp_in  | Alpha Capital                                                                   |            |
      | assistant    | You are invested in *1 fund*: Macro Fund.                                       |            |
      | user         | Any payments pending from my side?                                              |            |
      | assistant    | None are due.                                                                   |            |

  # H5 — Happy path: the tab lists the conversation, with the investor, the user, the count and the last message
  Scenario: Conversations are listed
    Given I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    Then the conversations list has these rows:
      | Kumar Family Office | Priya | 6 | None are due. |
    And the WhatsApp conversation cards show 1 conversation, 6 messages and 1 investor

  # H6 — Happy path: the transcript shows both sides in order; the menu only says what was chosen; the number is masked
  Scenario: A conversation's transcript
    Given I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    And I open the conversation with "Kumar Family Office"
    Then the transcript shows, in order:
      | How many funds am I invested in?                 |
      | Fund-manager menu · Priya chose Alpha Capital    |
      | Priya sent “Alpha Capital” · not sent to the assistant |
      | You are invested in 1 fund: Macro Fund.          |
      | Any payments pending from my side?               |
      | None are due.                                    |
    And the transcript does not show "Beta Partners"
    And Priya's WhatsApp number is shown with only its last 4 digits

  # E21 — Edge case: a statement sent with an answer — the answer names it, the 📎 row links to the document's
  # page here, and the presigned S3 link (dead 15 minutes after it was made) is not shown
  Scenario: A document sent with an answer
    Given Priya's conversation with Alpha Capital also has a statement sent with an answer
    And I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    And I open the conversation with "Kumar Family Office"
    Then the transcript shows "Here is your statement: 📎 SOA 2025"
    And the transcript offers the buttons "Show all my statements" and "Show my commitments"
    And the transcript links "📎 SOA 2025" to the document's page
    And the transcript links "SOA 2025" to the document's page
    And the transcript does not show "amazonaws"

  # E12 — Edge case: the period hides older conversations by default; search finds by investor name
  Scenario: Period and search
    Given Alpha Capital's LP Assistant also had a WhatsApp conversation 40 days ago with Rohan of "Mehta Trust"
    And I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    Then the conversations list shows only "Kumar Family Office"
    When I choose the period "All time"
    Then the conversations list shows "Kumar Family Office" and "Mehta Trust"
    When I search the conversations for "Kumar"
    Then the conversations list shows only "Kumar Family Office"

  # X1 — Error case: another fund manager's admin cannot open Alpha's conversation, even by its link
  Scenario: Another fund manager's conversations
    Given I am Ravi, a company admin of "Beta Partners"
    When I open the link of Priya's conversation with Alpha Capital
    Then I am refused and see none of the conversation

  # X2 — Error case: an Alpha employee who is not a company admin has no tab, and the link is refused
  Scenario: Not a company admin
    Given I am Arjun, an employee of "Alpha Capital" who is not a company admin
    When I open Alpha Capital's LP Assistant
    Then there is no WhatsApp conversations tab
    When I open the link of Alpha Capital's WhatsApp conversations list
    Then I am refused and see none of the conversation

  # X3 — Error case: the investor cannot open the fund manager's screen
  Scenario: The investor opens the screen
    Given I am Priya, the investor
    When I open the link of Alpha Capital's WhatsApp conversations list
    Then I am refused and see none of the conversation

  # X4 — Error case: what Priya asked Beta is not Alpha's — not listed, and its link under Alpha's assistant is refused
  Scenario: What the investor asked another fund manager
    Given Priya also has a WhatsApp conversation with Beta Partners' LP Assistant, asking "What is my Beta commitment?"
    And I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    Then the conversations list shows only "Kumar Family Office"
    When I open the link of Priya's Beta conversation under Alpha Capital's LP Assistant
    Then I am refused and see none of the conversation
    And I do not see "What is my Beta commitment?"

  # X7 — Error case: a conversation left at the fund-manager menu is filed under the first fund manager until a
  # choice is made; nobody picked Alpha, so it is not Alpha's — not listed, and its link is refused (staging:
  # Awesome Fund listed "Hi" + the menu, labelled "chose Awesome Fund")
  Scenario: A conversation left at the fund-manager menu
    Given Priya also left a WhatsApp conversation at the fund-manager menu, filed under Alpha Capital's LP Assistant:
      | whatsapp_in  | What is my Beta commitment?                                                    |            |
      | whatsapp_out | Hi Priya 👋 Which fund manager is your question about? • *Alpha Capital* • *Beta Partners* | agent_menu |
    And I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    Then the conversations list shows only "Kumar Family Office"
    And the WhatsApp conversation cards show 1 conversation, 6 messages and 1 investor
    When I open the link of Priya's conversation left at the fund-manager menu
    Then I am refused and see none of the conversation
    And I do not see "What is my Beta commitment?"

  # E26 — Edge case: a button the investor tapped, asked as the full question on the next row, says it was asked —
  # not "not sent to the assistant"
  Scenario: A tapped suggestion in the transcript
    Given Priya's conversation with Alpha Capital goes on:
      | whatsapp_in | Show my distributions r…       |
      | user        | Show my distributions received |
      | assistant   | You have received none yet.    |
    And I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    And I open the conversation with "Kumar Family Office"
    Then the transcript shows "Priya picked “Show my distributions r…” · asked in full below"
    And the transcript shows "Priya sent “Alpha Capital” · not sent to the assistant"

  # E27 — Edge case: "menu" typed and the menu left unanswered — the transcript does not claim Alpha was chosen
  Scenario: A menu the investor left without choosing
    Given Priya's conversation with Alpha Capital goes on:
      | whatsapp_in  | menu                                                                                     |            |
      | whatsapp_out | Hi Priya 👋 How can I help you today? • *Alpha Capital* • *Beta Partners* | agent_menu |
    And I am Meera, a company admin of "Alpha Capital"
    When I open the WhatsApp conversations tab of Alpha Capital's LP Assistant
    And I open the conversation with "Kumar Family Office"
    Then the transcript shows "Fund-manager menu · Priya chose Alpha Capital"
    And the transcript shows "Fund-manager menu · no fund manager chosen"
    And the transcript does not show "Beta Partners"

  # Query budget (design.md › Query budget): the list's queries do not grow with its rows
  Scenario: The list's queries do not grow with its rows
    Given Alpha Capital's LP Assistant has 8 more WhatsApp conversations
    And I am Meera, a company admin of "Alpha Capital"
    Then opening the WhatsApp conversations tab runs at most 60 database queries
