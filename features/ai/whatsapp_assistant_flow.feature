@whatsapp_assistant_flow @ai @notification
Feature: The LP Assistant on WhatsApp answers without getting in the way
  As an investor chatting with my fund manager's assistant on WhatsApp
  I want my question answered straight away, in one conversation, in messages I can read on a phone
  So that I don't get stuck in menus or get an answer about the wrong fund

  # 2026-12-06, staging: an investor with access at two fund managers asked "How many funds am I
  # invested in" and got a one-button menu instead of an answer (two LP Assistants collapsed into one
  # "Investment queries" button), then a list of funds from three fund managers. They picked "Fund 1",
  # were told "I'll answer your questions about Fund 1", and the answer was about Macro Fund — the
  # assistant ignores the picked fund. Their next question went back to the one-button menu, because
  # the assistant had started its own session and the dispatcher picked that one up with no state.
  #
  # Worked examples W1–W18 are named in WhatsappChatDispatcher, WhatsappAgentJob, WhatsappInbox and
  # WhatsappResponseFormatter.

  Background:
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital |

  # ── Choosing the assistant ─────────────────────────────────────────────────────────────────────

  # W1 / W5 — Happy path: one fund manager — the first question is answered at once, with no menu, and the
  # assistant is asked about the investor (all their funds there, as on the web), not about one fund
  Scenario: The first question is answered straight away
    When the investor sends "What is my commitment?" on WhatsApp
    Then the assistant receives "What is my commitment?"
    And the assistant was asked about the investor, with the assistant of "Alpha Capital"
    And the investor receives only the text "Here you go."

  # W2 / W8 — Happy path: two fund managers — one button each, named by the fund manager; the question
  # sent first is answered after the tap
  Scenario: With two fund managers the question waits for the choice
    Given the investor also has funds at "Beta Partners"
    When the investor sends "How many funds am I invested in?" on WhatsApp
    Then the investor receives the buttons:
      | Alpha Capital |
      | Beta Partners |
    And the buttons' message says "Which fund manager is your question about?"
    And the assistant has not been asked anything
    When the investor taps the button "Beta Partners"
    Then the assistant receives "How many funds am I invested in?"
    And the assistant was asked about the investor, with the assistant of "Beta Partners"

  # W6 — Edge case: a greeting is not a question to hold; the choice is followed by the welcome
  Scenario: A greeting gets the menu, then the welcome
    Given the investor also has funds at "Beta Partners"
    When the investor sends "hi" on WhatsApp
    Then the buttons' message says "How can I help you today?"
    When the investor taps the button "Alpha Capital"
    Then the investor receives the buttons:
      | My commitments   |
      | Payments due     |
      | Latest statement |
    And the buttons' message says "I'm the investor assistant for *Alpha Capital*."
    And the assistant has not been asked anything

  # W7 — Edge case: a question typed at the menu instead of a choice is kept, and the menu is offered again
  Scenario: A question typed at the menu is answered after the choice
    Given the investor also has funds at "Beta Partners"
    When the investor sends "hi" on WhatsApp
    And the investor sends "What is my IRR?" on WhatsApp
    Then the buttons' message says "Please pick one first, then I'll answer your question."
    When the investor sends "1" on WhatsApp
    Then the assistant receives "What is my IRR?"
    And the assistant was asked about the investor, with the assistant of "Alpha Capital"

  # W12 — Edge case: a fund manager without WhatsApp switched on is not offered, so there is no menu
  Scenario: A fund manager without WhatsApp is not offered
    Given the investor also has funds at "Beta Partners", which has WhatsApp off
    When the investor sends "What is my commitment?" on WhatsApp
    Then the assistant receives "What is my commitment?"
    And the assistant was asked about the investor, with the assistant of "Alpha Capital"

  # ── One conversation ───────────────────────────────────────────────────────────────────────────

  # W3 — Happy path: the second question is answered in the same conversation, not sent back to the menu.
  # The real chat operation runs here (only the model is scripted), because the bug was the operation
  # starting a second session.
  Scenario: A follow-up question stays in the same conversation
    Given the assistant really answers, with a scripted model replying "Your commitment is *$1,000,000*."
    When the investor sends "What is my commitment?" on WhatsApp
    And the investor sends "Any payments pending from my side?" on WhatsApp
    Then the investor received 2 answers and no menu
    And the investor has one WhatsApp conversation, holding both questions and both answers

  # W4 — Happy path: a tapped starter question reaches the assistant as the full question
  Scenario: The investor taps a starter question
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Payments due"
    Then the assistant receives "Do I have any capital call payments due?"

  # W14 — Edge case: a conversation an older release left waiting for a fund starts over
  Scenario: A conversation left waiting for a fund starts over
    Given the investor's WhatsApp conversation is waiting for a fund to be chosen
    When the investor sends "What is my commitment?" on WhatsApp
    Then the assistant receives "What is my commitment?"
    And the investor has one WhatsApp conversation

  # ── Words that are not questions ───────────────────────────────────────────────────────────────

  # W10 — Edge case: "done" inside a question does not end the chat; "thanks" on its own does
  Scenario: Only a message that is just a goodbye ends the chat
    When the investor sends "Is my payment done?" on WhatsApp
    Then the assistant receives "Is my payment done?"
    When the investor sends "Thanks!" on WhatsApp
    Then the investor receives the text:
      """
      Glad I could help 🙏
      Message me any time you have another question.
      """
    And the assistant was asked 1 question

  # W11 — Edge case: a voice note has no text; the investor is told to type, and the assistant is not asked
  Scenario: A voice note
    When the investor sends a voice note on WhatsApp
    Then the investor receives the text "I can only read text messages for now. Please type your question."
    And the assistant has not been asked anything

  # ── Delivery ───────────────────────────────────────────────────────────────────────────────────

  # W13 — Edge case: messages that arrive while an answer is being worked out wait, then are answered in order
  Scenario: Messages sent while an answer is on its way are answered in order
    Given the investor's earlier message is still being answered
    When the investor sends "What is my commitment?" on WhatsApp
    And the investor sends "And my unfunded amount?" on WhatsApp
    Then the assistant has not been asked anything
    When the earlier answer is sent
    Then the assistant was asked, in order:
      | What is my commitment?  |
      | And my unfunded amount? |

  # W17 — Edge case: WATI posts the same message twice; it is answered once
  Scenario: A message delivered twice is answered once
    When WATI delivers the message "What is my commitment?" twice
    Then the assistant was asked 1 question

  # W16 — Edge case: an answer over WhatsApp's 4,096-character limit goes as two messages, split between
  # paragraphs, with nothing cut off
  Scenario: A long answer is sent in parts
    Given the assistant will answer with 2 paragraphs of 3000 characters
    When the investor sends "Explain my statement" on WhatsApp
    Then the investor receives 2 text messages holding the whole answer

  # W15 — Error case: the assistant fails; the investor is told, not left waiting
  Scenario: The assistant fails
    Given the assistant will fail
    When the investor sends "What is my commitment?" on WhatsApp
    Then the investor receives the text "Sorry, something went wrong while answering that. Please try again in a minute."

  # W18 — Error case: a number on nobody's profile gets one short reply a day, not silence
  Scenario: A number that is not registered
    When an unregistered number sends "hi" on WhatsApp, twice
    Then that number received 1 message saying "isn't linked to an account yet"
