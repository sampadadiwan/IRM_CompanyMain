# add-support-assistant — the gate (card ②): who gets the Support Assistant. Every switch is checked on
# the dashboard button, the window, the question and again when the background turn starts.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H1, E1, X1, X3–X7, X10)
@support_assistant @ai @notification
Feature: Support Assistant gate

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H1, E1 — Happy path: every switch on, a company admin with an allowed role sees the button and the why-suggestions
  Scenario: All switches on
    When Meera opens her dashboard
    Then the dashboard offers the Support Assistant
    When Meera opens the Support Assistant
    Then the Support Assistant suggests "Why is this investor's uncalled commitment what it is?"

  # X1, X3, X4 — Error case: any one switch off hides the button
  Scenario Outline: A switch is off
    Given CapHive turns off "<switch>" for Golden Angels
    When Meera opens her dashboard
    Then the dashboard does not offer the Support Assistant
    When Meera opens the Support Assistant's address directly
    Then the Support Assistant window is refused

    Examples:
      | switch                      |
      | Support Assistant           |
      | AI client integration       |
      | the firm's AI client switch |

  # X5 — Error case: Meera's role is not on the firm's allowed list
  Scenario: Role not allowed
    Given Meera's role is not on the firm's allowed list
    When Meera opens her dashboard
    Then the dashboard does not offer the Support Assistant

  # X7 — Happy path: CapHive support using "Login as" gets the assistant even when the firm has it switched off
  Scenario: CapHive support signed in as the firm
    Given Meera is signed in as CapHive support
    And CapHive turns off "Support Assistant" for Golden Angels
    When Meera opens her dashboard
    Then the dashboard offers the Support Assistant

  # X7 — Security: what support asks under "Login as" is support's own; the client never sees it, and support can't act as them
  Scenario: The client does not see what support asked
    Given Meera is signed in as CapHive support
    And CapHive turns off "Support Assistant" for Golden Angels
    And the model will answer "The unfunded amount is the commitment less what was called."
    When Meera asks the Support Assistant "Why is my unfunded zero?"
    Then the Support Assistant answers "The unfunded amount is the commitment less what was called"
    And the model was not offered "escalate_to_human, fix_document_template"
    Given CapHive turns on the Support Assistant for Golden Angels
    When Meera signs in herself and opens the Support Assistant
    Then Meera's Support Assistant does not show support's question "Why is my unfunded zero?"

  # H41 — Happy path: CapHive support's own login in the firm gets it, like the firm's own users
  Scenario: CapHive support's own login in the firm
    Given Meera's login is CapHive support's own login in the firm
    When Meera opens her dashboard
    Then the dashboard offers the Support Assistant

  # X69 — Error case: the switch goes off during a WhatsApp session; the next question is refused without asking the model.
  # Two questions first: from the second one the session is active, which is where the gate was not asked before
  Scenario: Switched off during a WhatsApp session
    Given Meera uses the Support Assistant on WhatsApp
    And the model will answer "## Summary\nThe unfunded amount is the commitment less what was called."
    When Meera sends "Why is my unfunded zero?" on WhatsApp
    And Meera sends "And the called amount?" on WhatsApp
    Then Meera's WhatsApp reply says "The unfunded amount is the commitment less what was called"
    Given CapHive turns off "Support Assistant" for Golden Angels
    When Meera sends "And what about the NAV?" on WhatsApp
    Then Meera's WhatsApp reply says "This assistant is no longer available."
    And the model was asked 2 questions

  # E55 — Edge case: the 51st question of the day on WhatsApp gets the web's daily-limit text
  Scenario: Daily limit on WhatsApp
    Given Meera uses the Support Assistant on WhatsApp
    And Meera has asked 50 questions today
    When Meera sends "One more?" on WhatsApp
    Then Meera's WhatsApp reply says "You've reached today's limit of 50 questions"
    And the model was not asked

  # E56 — Edge case: a WhatsApp question over 2,000 characters gets the web's too-long text
  Scenario: Question length on WhatsApp
    Given Meera uses the Support Assistant on WhatsApp
    When Meera sends a question of 2001 characters on WhatsApp
    Then Meera's WhatsApp reply says "Question is too long (2,000 characters at most)"
    And the model was not asked

  # X10 — Error case: the switch goes off after the question was saved; the turn ends without asking the model
  Scenario: Switched off before the answer runs
    Given Meera's question "Why is my unfunded zero?" is waiting to be answered
    And CapHive turns off "Support Assistant" for Golden Angels
    When the waiting answer runs
    Then the waiting answer reads "This assistant is no longer available."
    And the model was not asked
