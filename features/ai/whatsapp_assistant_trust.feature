@whatsapp_assistant_trust @ai @notification
Feature: WhatsApp answers the person holding the phone, as they set it up
  As an investor with one or more CapHive logins on my phone number
  I want the WhatsApp assistant to answer only when I have switched WhatsApp on, across all my logins
  So that WhatsApp reaches my data the way signing in on the web does, and nobody else's

  # Worked examples: openspec/changes/whatsapp-assistant-trust/design.md#worked-examples
  # (H = happy path, E = edge case, X = error case). Code comments name the same IDs.

  Background:
    Given a WhatsApp investor with funds at these fund managers:
      | Alpha Capital |

  # ── Who is writing ─────────────────────────────────────────────────────────────────────────────

  # H1 — Happy path: one login with WhatsApp switched on is answered by its fund manager's assistant, no menu
  Scenario: One login with WhatsApp on is answered
    When the investor sends "What is my unfunded commitment?" on WhatsApp
    Then the assistant receives "What is my unfunded commitment?"
    And the assistant was asked about the investor, with the assistant of "Alpha Capital"
    And the investor receives only the text "Here you go."

  # E1 — Edge case: the login's own WhatsApp switch is off — told how to turn it on; the assistant is not asked
  Scenario: WhatsApp switched off in the profile
    Given the investor's WhatsApp is turned off in their profile
    When the investor sends "What is my unfunded commitment?" on WhatsApp
    Then the investor receives only the text:
      """
      WhatsApp is turned off in your CapHive profile.
      Turn it on under My profile to chat with the assistant here.
      """
    And the assistant has not been asked anything

  # E14 — Edge case: the investor access's WhatsApp setting is for notices — off, the assistant still answers
  Scenario: The investor access's WhatsApp setting does not stop the assistant
    Given the investor's access at "Alpha Capital" has WhatsApp off
    When the investor sends "What is my unfunded commitment?" on WhatsApp
    Then the assistant receives "What is my unfunded commitment?"
    And the investor receives only the text "Here you go."

  # ── STOP ───────────────────────────────────────────────────────────────────────────────────────

  # E6 — Edge case: "stop" on its own says where to stop messages; no setting changes, the assistant is not asked
  Scenario: STOP says how to stop WhatsApp messages
    When the investor sends "stop" on WhatsApp
    Then the investor receives only the text "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile."
    And the assistant has not been asked anything
    And the investor's WhatsApp is still switched on

  # E7 — Edge case: "stop" inside a sentence is a question
  Scenario: STOP inside a sentence is a question
    When the investor sends "stop the reminder for call 3" on WhatsApp
    Then the assistant receives "stop the reminder for call 3"

  # ── Order ──────────────────────────────────────────────────────────────────────────────────────

  # E13 — Edge case: two logins share the phone; messages that arrive while an answer is on its way wait,
  # then are answered one at a time, in order
  Scenario: Messages from a number with two logins are answered in order
    Given the investor has a second login on the same number
    And the investor's earlier message is still being answered
    When the investor sends "What is my commitment?" on WhatsApp
    And the investor sends "And my unfunded amount?" on WhatsApp
    Then the assistant has not been asked anything
    When the earlier answer is sent
    Then the assistant was asked, in order:
      | What is my commitment?  |
      | And my unfunded amount? |

  # ── Choices across logins ──────────────────────────────────────────────────────────────────────

  # H2 — Happy path: two logins on the phone, at two fund managers — one menu; Beta answers as the second login
  Scenario: Two logins at two fund managers share one menu
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    When the investor sends "How many funds am I invested in?" on WhatsApp
    Then the investor receives the buttons:
      | Alpha Capital |
      | Beta Partners |
    When the investor taps the button "Beta Partners"
    Then the assistant receives "How many funds am I invested in?"
    And the assistant was asked about the second login, with the assistant of "Beta Partners"

  # H3 — Happy path: both logins have access at the same fund manager — two choices, named by investor
  Scenario: Two logins at the same fund manager are two choices
    Given the investor's first login is for "Kumar Family Office"
    And the investor has a second login on the same number, with funds at "Alpha Capital"
    When the investor sends "What is my commitment?" on WhatsApp
    Then the investor receives the buttons:
      | Kumar Family Office |
      | Priya Sharma        |
    And the buttons' message says "• *Alpha Capital · Kumar Family Office*: your investments with them"
    And the buttons' message says "• *Alpha Capital · Priya Sharma*: your investments with them"
    When the investor taps the button "Priya Sharma"
    Then the assistant receives "What is my commitment?"
    And the assistant was asked about the second login, with the assistant of "Alpha Capital"

  # E2 — Edge case: the second login has WhatsApp off — it adds nothing; Alpha answers as the first, no menu
  Scenario: A login with WhatsApp off is left out
    Given the investor has a second login on the same number, with WhatsApp off and funds at "Beta Partners"
    When the investor sends "What is my commitment?" on WhatsApp
    Then the assistant receives "What is my commitment?"
    And the assistant was asked about the investor, with the assistant of "Alpha Capital"
    And the investor receives only the text "Here you go."

  # X5 — Error case: the access is revoked mid-conversation — the next question is refused, nothing is asked
  Scenario: Access revoked during a conversation
    Given the investor is chatting with the investment assistant of "Alpha Capital" on WhatsApp
    And the investor's access at "Alpha Capital" is revoked
    When the investor sends "What is my commitment?" on WhatsApp
    Then the investor receives only the text:
      """
      Sorry, no assistant is available for your account on WhatsApp yet.
      Please contact your fund manager.
      """
    And the assistant has not been asked anything

  # ── Welcome ────────────────────────────────────────────────────────────────────────────────────

  # H7 — Happy path: the welcome says the fund manager can see the conversation
  Scenario: The welcome says who can see the conversation
    When the investor sends "hi" on WhatsApp
    Then the buttons' message ends "Alpha Capital can see this conversation."

  # ── Limits ─────────────────────────────────────────────────────────────────────────────────────

  # E3 — Edge case: the 50th question of the day is answered, the 51st refused before reaching the assistant
  Scenario: Fifty questions a day per fund manager
    Given the investor has asked 49 questions today at "Alpha Capital"
    When the investor sends "Question fifty?" on WhatsApp
    Then the investor receives only the text "Here you go."
    When the investor sends "Question fifty-one?" on WhatsApp
    Then the investor receives only the text "You've reached today's limit of 50 questions. Please try again tomorrow or contact support."
    And the assistant was asked 1 question

  # E4 — Edge case: 2,000 characters are allowed, 2,001 refused
  Scenario: A question longer than 2,000 characters is refused
    When the investor sends a question of 2000 characters on WhatsApp
    Then the investor receives only the text "Here you go."
    When the investor sends a question of 2001 characters on WhatsApp
    Then the investor receives only the text "Question is too long (2,000 characters at most)"
    And the assistant was asked 1 question

  # E5 — Edge case: at the limit, a menu tap, STOP and a goodbye are not questions — none is refused for the limit
  Scenario: Taps, STOP and goodbyes are not counted
    Given the investor also has funds at "Beta Partners"
    And the investor has asked 50 questions today at "Alpha Capital"
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "STOP" on WhatsApp
    And the investor sends "Thanks!" on WhatsApp
    Then no message mentioned the daily limit
    And the assistant has not been asked anything

  # E10 — Edge case: the limit is per fund manager — 50 at Alpha leaves Beta open
  Scenario: The limit is counted per fund manager
    Given the investor also has funds at "Beta Partners"
    And the investor has asked 50 questions today at "Alpha Capital"
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Beta Partners"
    And the investor sends "What is my commitment?" on WhatsApp
    Then the assistant receives "What is my commitment?"
    And the assistant was asked about the investor, with the assistant of "Beta Partners"

  # ── Complete transcripts ───────────────────────────────────────────────────────────────────────

  # H4 — Happy path: the menu, the tap and the held question are saved in the conversation, in the order they happened
  Scenario: The fund-manager menu is saved with the conversation
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    And the assistant really answers, with a scripted model replying "You are invested in 1 fund."
    When the investor sends "How many funds am I invested in?" on WhatsApp
    And the investor taps the button "Alpha Capital"
    Then the investor's WhatsApp conversation with "Alpha Capital" holds, in order:
      | user         | How many funds am I invested in?           |
      | whatsapp_out | Which fund manager is your question about? |
      | whatsapp_in  | Alpha Capital                              |
      | assistant    | You are invested in 1 fund.                |

  # E9 — Edge case: the held question is saved once, when it was sent — before the menu
  Scenario: A held question is saved once
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    And the assistant really answers, with a scripted model replying "You are invested in 1 fund."
    When the investor sends "How many funds am I invested in?" on WhatsApp
    And the investor taps the button "Alpha Capital"
    Then the question "How many funds am I invested in?" is saved once, before the menu

  # E8 — Edge case: the next question's history is the earlier question and answer — not the menu or the tap
  Scenario: The menu is not part of the assistant's history
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    And the assistant really answers, with a scripted model replying "You are invested in 1 fund."
    When the investor sends "How many funds am I invested in?" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "And my commitment?" on WhatsApp
    Then the model was given only these earlier turns:
      | user      | How many funds am I invested in? |
      | assistant | You are invested in 1 fund.      |

  # E11 — Edge case: switching fund manager after an answer starts a new conversation for Beta (the second
  # login), which takes the menu round with it; Alpha's conversation is left as it was
  Scenario: Switching fund manager starts a new conversation
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    And the assistant really answers, with a scripted model replying "You are invested in 1 fund."
    When the investor sends "How many funds am I invested in?" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "menu" on WhatsApp
    And the investor taps the button "Beta Partners"
    And the investor sends "What is my commitment at Beta?" on WhatsApp
    Then the investor's WhatsApp conversation with "Alpha Capital" holds, in order:
      | user         | How many funds am I invested in?           |
      | whatsapp_out | Which fund manager is your question about? |
      | whatsapp_in  | Alpha Capital                              |
      | assistant    | You are invested in 1 fund.                |
    And the investor's WhatsApp conversation with "Beta Partners" holds, in order:
      | whatsapp_in  | menu                                      |
      | whatsapp_out | How can I help you today?                 |
      | whatsapp_in  | Beta Partners                             |
      | whatsapp_out | I'm the investor assistant for *Beta Partners* |
      | user         | What is my commitment at Beta?            |
      | assistant    | You are invested in 1 fund.               |
    And the investor's WhatsApp conversation with "Beta Partners" is the second login's

  # E15 — Edge case: switching back to the fund manager listed first (Beta, then Alpha) also starts a new
  # conversation; "menu" does not hand Beta's answered conversation to Alpha
  Scenario: Switching back to the first fund manager keeps the other's conversation
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    And the assistant really answers, with a scripted model replying "You are invested in 1 fund."
    When the investor sends "What is my commitment at Beta?" on WhatsApp
    And the investor taps the button "Beta Partners"
    And the investor sends "menu" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "How many funds am I invested in?" on WhatsApp
    Then the investor's WhatsApp conversation with "Beta Partners" holds, in order:
      | user         | What is my commitment at Beta?             |
      | whatsapp_out | Which fund manager is your question about? |
      | whatsapp_in  | Beta Partners                              |
      | assistant    | You are invested in 1 fund.                |
    And the investor's WhatsApp conversation with "Beta Partners" is the second login's
    And the investor's WhatsApp conversation with "Alpha Capital" holds, in order:
      | whatsapp_in  | menu                                           |
      | whatsapp_out | How can I help you today?                      |
      | whatsapp_in  | Alpha Capital                                  |
      | whatsapp_out | I'm the investor assistant for *Alpha Capital* |
      | user         | How many funds am I invested in?               |
      | assistant    | You are invested in 1 fund.                    |

  # E16 — Edge case: a conversation with only a welcome (no question yet) is still that fund manager's; switching
  # to Beta starts a new one, so Beta never sees Alpha's welcome
  Scenario: Switching before asking anything leaves the welcome with its fund manager
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "menu" on WhatsApp
    And the investor taps the button "Beta Partners"
    Then the investor's WhatsApp conversation with "Alpha Capital" holds, in order:
      | whatsapp_in  | hi                                             |
      | whatsapp_out | How can I help you today?                      |
      | whatsapp_in  | Alpha Capital                                  |
      | whatsapp_out | I'm the investor assistant for *Alpha Capital* |
    And the investor's WhatsApp conversation with "Beta Partners" holds, in order:
      | whatsapp_in  | menu                                           |
      | whatsapp_out | How can I help you today?                      |
      | whatsapp_in  | Beta Partners                                  |
      | whatsapp_out | I'm the investor assistant for *Beta Partners* |

  # E17 — Edge case: a button tapped on the first menu, still in the chat, while talking to Alpha switches to Beta
  # (as "menu" then the tap would); it is not sent to Alpha's assistant as a question
  Scenario: Tapping an earlier menu's button switches fund manager
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "How many funds am I invested in?" on WhatsApp
    And the investor taps the button "Beta Partners"
    And the investor sends "What is my commitment at Beta?" on WhatsApp
    Then the assistant was asked, in order:
      | How many funds am I invested in? |
      | What is my commitment at Beta?   |
    And the assistant was asked about the second login, with the assistant of "Beta Partners"

  # E18 — Edge case: "main menu" and "back", as the whole message, open the fund-manager menu like "menu"
  Scenario Outline: "<message>" opens the menu
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "<message>" on WhatsApp
    Then the investor receives the buttons:
      | Alpha Capital |
      | Beta Partners |
    And the assistant was asked 0 questions

    Examples:
      | message   |
      | Main menu |
      | back      |
      | MENU      |

  # E19 — Edge case: a bare number while chatting is not a menu pick — it goes to the current fund manager
  Scenario: A number typed in a conversation does not switch fund manager
    Given the investor has a second login on the same number, with funds at "Beta Partners"
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "2" on WhatsApp
    Then the assistant was asked 1 question
    And the assistant was asked about the investor, with the assistant of "Alpha Capital"

  # E20 — Edge case: a suggestion button from an earlier message (its title cut to 20 characters by WhatsApp)
  # reaches the assistant as the full question shown in that message's list, not as "…"
  Scenario: Tapping a starter question from the welcome after another answer
    Given the assistant really answers, with a scripted model replying:
      """
      You are invested in 1 fund.

      ## Options
      - Show my capital commitments
      - Show portfolio companies
      """
    When the investor sends "hi" on WhatsApp
    And the investor sends "What is my IRR?" on WhatsApp
    And the investor taps the button "My commitments"
    Then the last question saved is "What are my commitments and unfunded amounts?"

  # E20 — Edge case: the same for an earlier answer's suggestion, after the welcome's buttons replaced it
  Scenario: Tapping an earlier answer's suggestion sends the full question
    Given the assistant really answers, with a scripted model replying:
      """
      You are invested in 1 fund.

      ## Options
      - Show my capital commitments
      - Show portfolio companies
      """
    When the investor sends "What is my IRR?" on WhatsApp
    And the investor sends "menu" on WhatsApp
    And the investor taps the button "Show portfolio comp…"
    Then the last question saved is "Show portfolio companies"

  # E24 — Edge case: the conversation went quiet, and the investor taps "Beta Partners" on the old menu still in
  # the chat — that is the choice: Beta's welcome, not a held question sent to Beta once the menu is answered
  # (staging: "Demo Fund" was held, then asked of Demo Fund's assistant, which answered with a portfolio summary)
  Scenario: Starting a new conversation with a fund manager's name chooses it
    Given the investor also has funds at "Beta Partners"
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Alpha Capital"
    And the investor sends "How many funds am I invested in?" on WhatsApp
    And the WhatsApp conversation goes quiet for 31 minutes
    And the investor taps the button "Beta Partners"
    Then the investor's WhatsApp conversation with "Beta Partners" holds, in order:
      | whatsapp_in  | Beta Partners                                  |
      | whatsapp_out | I'm the investor assistant for *Beta Partners* |
    And the assistant was asked, in order:
      | How many funds am I invested in? |

  # E25 — Edge case: a cut suggestion button on an answer from a conversation that went quiet is asked in full, of
  # the fund manager whose answer offered it — no menu (staging: "Show my latest Statemen…" was held, the investor
  # picked the other fund manager, and the cut title was what that assistant got)
  Scenario: Tapping a suggestion from an earlier conversation asks its fund manager
    Given the investor also has funds at "Beta Partners"
    And the assistant really answers, with a scripted model replying:
      """
      You are invested in 1 fund.

      ## Options
      - Show my latest Statement of Account
      - Show portfolio companies
      """
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Beta Partners"
    And the investor sends "How many funds am I invested in?" on WhatsApp
    And the WhatsApp conversation goes quiet for 31 minutes
    And the investor taps the button "Show my latest Stat…"
    Then the last question saved is "Show my latest Statement of Account", in the conversation with "Beta Partners"
    And the investor has no WhatsApp conversation left at the fund-manager menu

  # E25 — Edge case: a suggestion whose button shows it whole ("Show portfolio companies" fits) may just be typed —
  # held, and the menu asks which fund manager, as for any first question (W2)
  Scenario: A whole suggestion from an earlier conversation still asks which fund manager
    Given the investor also has funds at "Beta Partners"
    And the assistant really answers, with a scripted model replying:
      """
      You are invested in 1 fund.

      ## Options
      - Show my latest Statement of Account
      - Show portfolio companies
      """
    When the investor sends "hi" on WhatsApp
    And the investor taps the button "Beta Partners"
    And the investor sends "How many funds am I invested in?" on WhatsApp
    And the WhatsApp conversation goes quiet for 31 minutes
    And the investor sends "Show portfolio companies" on WhatsApp
    Then the buttons' message says "Which fund manager is your question about?"
    And the last question saved is "How many funds am I invested in?"

  # E21 — Edge case: a document the answer links arrives as an attachment, before the answer; the answer names it
  # and the ~800-character S3 link (dead after 15 minutes) is never sent
  Scenario: A linked statement is sent as an attachment
    Given Priya's fund "Alpha Capital Fund I" has the document "SOA 2025"
    And the assistant answers with a link to that document
    When the investor sends "Send me my latest statement" on WhatsApp
    Then the investor receives the document "SOA 2025" as an attachment, before the answer
    And the attachment is named "SOA 2025.png"
    And the WhatsApp answer says "📎 *SOA 2025* (attached above)"
    And the WhatsApp answer does not say "valid for"
    And no WhatsApp message holds the S3 link
    And the transcript row "SOA 2025" says the document was "attached"

  # E22 — Edge case: WATI refuses the file — the answer gives the document's page in CapHive instead (a short
  # link that asks the investor to log in and never expires), still not the S3 link
  Scenario: The attachment is refused
    Given Priya's fund "Alpha Capital Fund I" has the document "SOA 2025"
    And the assistant answers with a link to that document
    And WATI refuses attachments
    When the investor sends "Send me my latest statement" on WhatsApp
    Then the investor receives no attachment
    And the answer gives the document's page in CapHive
    And no WhatsApp message holds the S3 link
    And the transcript row "SOA 2025" says the document was "linked"

  # E23 — Edge case: an answer listing more than 3 documents ("List all my statements") sends none as files —
  # each is a short CapHive link — so a long history is not a flood of PDFs; still no S3 link
  Scenario: Many statements in one answer
    Given Priya's fund "Alpha Capital Fund I" has 4 statements, and the assistant lists them all
    When the investor sends "List all my statements" on WhatsApp
    Then the investor receives no attachment
    And each statement is a CapHive link in the answer
    And no WhatsApp message holds the S3 link

  # E23 — Edge case: 3 documents are still sent as files
  Scenario: Three statements in one answer
    Given Priya's fund "Alpha Capital Fund I" has 3 statements, and the assistant lists them all
    When the investor sends "List all my statements" on WhatsApp
    Then the investor receives 3 attachments

  # X6 — Error case: the answer links a document this investor may not open (another fund manager's) — it is
  # named only: never attached, never linked
  Scenario: A linked document the investor may not open
    Given another fund manager's fund has the document "Gamma SOA"
    And the assistant answers with a link to that document
    When the investor sends "Send me my latest statement" on WhatsApp
    Then the investor receives no attachment
    And the WhatsApp answer says "*Gamma SOA*"
    And no WhatsApp message holds the S3 link
