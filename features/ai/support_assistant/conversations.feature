# add-support-assistant — one conversation: downloaded as a PDF (H47), sent to a colleague as a link (H48, X75, X76),
# deleted (H49, E60), kept to one topic (H50), and answered by the model Meera picks (H51, X77).
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H47–H51, E60, X75–X77)
@support_assistant @ai
Feature: Support Assistant conversations

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And the model will answer with a summary, key figures and a link to Golden Angels Fund I

  # H47 — Happy path: Meera downloads her conversation from the window; the PDF holds the question, the answer's
  # blocks, how it was worked out and the version line
  Scenario: Download a conversation as a PDF
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    And Meera downloads the Support Assistant conversation as a PDF
    Then the conversation PDF reads "Why is my unfunded zero?"
    And the conversation PDF reads "Summary"
    And the conversation PDF reads "Committed"
    And the conversation PDF reads "How this was worked out"
    And the conversation PDF reads "Based on app version test0001"
    And the conversation PDF reads "Page 1 of 1"

  # H48 — Happy path: a colleague who can open the fund opens Meera's link: read-only, with whose access it was
  # worked out, and can download it too
  Scenario: A colleague opens a shared conversation
    Given "Ravi Shah" is a company admin at Golden Angels with the Support Assistant on
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    And Meera copies the Support Assistant conversation's link
    And Ravi Shah opens the copied conversation link
    Then the shared conversation shows "Why is my unfunded zero?"
    And the shared conversation says "Meera Iyer shared this conversation"
    And the shared conversation has no question box
    When Ravi Shah downloads the shared conversation as a PDF
    Then the conversation PDF reads "Why is my unfunded zero?"

  # X75 — Error case: a colleague who cannot open the fund the answer links to is refused the whole conversation
  Scenario: A colleague without access to a linked record is refused
    Given "Priya Nair" is an employee at Golden Angels with no access to Golden Angels Fund I and the Support Assistant on
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    And Meera copies the Support Assistant conversation's link
    And Priya Nair opens the copied conversation link
    Then the shared conversation is refused

  # X76 — Error case: someone in another firm is refused, whatever they can see in their own
  Scenario: Another firm's user is refused
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    And Meera copies the Support Assistant conversation's link
    And "Arjun Rao" of "Other Capital" is signed in
    And Arjun Rao opens the copied conversation link
    Then the shared conversation is refused

  # H49, E60 — Happy path: Meera deletes the open conversation from the window; it leaves her list and its link
  # stops working, but it is only marked deleted, with its messages kept
  Scenario: Delete a conversation
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    And Meera copies the Support Assistant conversation's link
    And Meera deletes the open Support Assistant conversation
    Then the Support Assistant window is on a new conversation
    And Meera has 0 questions in the Support Assistant
    And the deleted conversation is kept with its 2 messages
    When Meera opens the copied conversation link
    Then the shared conversation is refused

  # H50 — Happy path: the window says to ask one thing per chat, and its link starts a new one
  Scenario: One topic per chat
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant says "Ask about one thing per chat"
    When Meera follows the hint to start a new chat
    Then the Support Assistant window is on a new conversation

  # H51 — Happy path: the model list holds only the firm's models, starts on Gemini 3.8 Flash, and the one Meera
  # picks answers and is named on the answer
  Scenario: Pick the model that answers
    Given Golden Angels is set up for "Google Gemini"
    When Meera opens the Support Assistant
    Then the Support Assistant's model is "Gemini 3.8 Flash"
    And the Support Assistant offers only "Google Gemini" models
    When Meera picks the model "Gemini 3.7 Flash"
    And Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the question was answered by "gemini-3.7-flash"
    And the answer is named as by "Gemini 3.7 Flash"

  # X77 — Error case: a model the firm is not set up for, sent directly, is never used
  Scenario: A model the firm is not set up for is not used
    Given Golden Angels is set up for "Google Gemini"
    When Meera posts the question "Why is my unfunded zero?" with the model "gpt-5.5"
    Then the question was not answered by "gpt-5.5"
