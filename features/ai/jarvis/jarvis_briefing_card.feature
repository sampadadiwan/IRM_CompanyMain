# add-jarvis-wow Phase 2 — the briefing card, Brief me, Dismiss and the firm's switches. The card is what CapHive noticed since the user
# last heard a briefing, read AS THE USER when the panel opens: silent, only records she may open, figures as they are now.
# Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 2 (H405–H408, E411–E417, X402); X403 and X404 are in
# features/security/jarvis_wow_isolation.feature. Gemini is never called: sittings are written to the database and the spoken
# `read_briefing` goes through the real tool-call endpoint, as Gemini's call arrives. Since Dec 19, 2026 it answers with the live brief
# (JarvisBrief, stubbed here; the card and its windows are in jarvis_brief_card.feature), not the inbox rows: these scenarios keep what
# is still the briefing card's job (scoping, the marker, the dashboard card) and check the tool's marker and answer.
@jarvis @ai @rack_test
Feature: Jarvis briefing card

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"
    And the briefing day of Demo Capital has been noted

  # H405 — Happy path: the card waits, silent; opening the panel starts nothing
  Scenario: Card waiting
    Given Meera last heard a briefing at "17/12/2026 18:05"
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing card says "2 things since 17/12/2026 18:05"
    # Outstanding is what the remittances still owe, as every Jarvis lookup says it (2026-12-20); before, the call's own amount less verified collections
    And the briefing card lists "Call 4 · Fund II overdue · ₹2,00,00,000.00 outstanding · owed by 4 investors"
    And the briefing card lists "Anil Kulkarni paid ₹1,10,00,000.00 · 08:12"
    And the briefing card does not list "Gita Nair"
    And the briefing card has the buttons Dismiss and Brief me
    And the briefing card's lines are links to the records
    And Meera still has 1 Jarvis session
    And Meera has no Jarvis sitting open

  # H406 — Happy path: Brief me reads the figures as they are now; the next panel open shows no card
  Scenario: Brief me
    Given Meera last heard a briefing at "17/12/2026 18:05"
    And the brief of Demo Capital is busy
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing as "b1"
    Then the model hears the spoken verdict "Two things need you today."
    And Meera's briefing marker is "18/12/2026 08:31"
    When Meera opens the Jarvis panel
    Then there is no briefing card

  # H407 — Happy path: Dismiss says nothing and the next open shows no card
  Scenario: Dismiss
    Given Meera last heard a briefing at "17/12/2026 18:05"
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    And Meera presses Dismiss on the card
    Then Meera has no Jarvis sitting open
    When Meera opens the Jarvis panel
    Then there is no briefing card
    And Meera's briefing marker is "18/12/2026 08:12"

  # (same rule as the scenario above) — the first card of a user who never used Jarvis: Dismiss still remembers, on a placeholder sitting that is never open
  Scenario: Dismiss before ever using Jarvis
    Given Meera has never used Jarvis
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing card says "2 things since 11/12/2026 08:30"
    When Meera presses Dismiss on the card
    And Meera opens the Jarvis panel
    Then there is no briefing card
    And Meera has no Jarvis sitting open

  # H408 — Happy path: the firm admin switches on documents and sets the line; the history shows both
  Scenario: Switch on with an amount
    When Arjun saves the briefing switches "call_overdue, payment_large, documents_added" with a large payment of "20000000"
    Then the page says "House rules saved. They apply from the next Jarvis session."
    And the briefing switches of Demo Capital are "call_overdue, payment_large, documents_added" and the line is 20000000
    And the house rules history shows "Briefing large amount" and "documents_added"

  # E411 — Edge case: nothing newer than the last briefing: no card, and read_briefing says so
  Scenario: Nothing new
    Given Meera last heard a briefing at "18/12/2026 08:20"
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then there is no briefing card
    And the brief of Demo Capital is empty
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing as "b1"
    Then the briefing answer is "All clear this week. Nothing needs the user."

  # E412 — Edge case: 26 unheard events: the card lists 20 and says 6 more (the model no longer hears these lines: see jarvis_brief_card.feature)
  Scenario: More than the caps
    Given Meera last heard a briefing at "17/12/2026 18:05"
    And Demo Capital has 24 more overdue calls on "Fund II" noted by the sweep
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing card says "26 things since 17/12/2026 18:05"
    And the briefing card has 20 lines
    And the briefing card says "and 6 more"

  # (same rule as the scenario above) — the budget for the card: a bounded number of queries however many events there are
  Scenario: Card queries are bounded
    Given Meera last heard a briefing at "17/12/2026 18:05"
    And Demo Capital has 24 more overdue calls on "Fund II" noted by the sweep
    When Meera opens the Jarvis panel counting queries
    Then the inbox took at most 10 queries

  # E431 — Edge case: an overdue call with no unpaid remittances (none issued yet) says only what is outstanding, never "owed by 0"
  # (owner, dev firm, 2026-12-19)
  Scenario: Overdue call with no remittances
    Given Meera last heard a briefing at "17/12/2026 18:05"
    And Demo Capital has 1 more overdue calls on "Fund II" noted by the sweep
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing line for "Late call 1" says it is outstanding and names no debtors

  # E413 — Edge case: Fund IX is not Meera's; its call is not listed and not counted
  Scenario: Record the user cannot open
    Given Meera last heard a briefing at "17/12/2026 18:05"
    And Fund IX of Demo Capital has "Call 1" overdue and noted by the sweep
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing card says "2 things since"
    And the briefing card does not list "Call 1"

  # E414 — Edge case: a kind switched off since the sweep and a record deleted since are dropped (Arjun sees every record)
  Scenario: Kind switched off, record deleted
    Given "Demo Capital" has a KYC for "Kavita Joshi" that expires on "17/12/2026"
    And "Demo Capital" has "Call 5" on "Fund II" overdue and noted by the sweep with the kinds "call_overdue, kyc_expired, payment_large"
    And Arjun last heard nothing
    When Arjun opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing card says "4 things since"
    And the briefing card lists "Kavita Joshi KYC expired"
    When "Demo Capital" switches on the briefings "call_overdue, payment_large"
    And the call "Call 5" is deleted
    And Arjun opens the Jarvis panel
    Then the briefing card says "2 things since"
    And the briefing card does not list "Kavita Joshi"
    And the briefing card does not list "Call 5"

  # E415 — Edge case: last heard 8 days ago: the briefing reaches back 7 days at most
  Scenario: Window at most 7 days
    Given Meera last heard a briefing at "08/12/2026 08:30"
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    Then the briefing card says "since 11/12/2026 08:30"

  # E416 — Edge case: heard is per user; Meera's Dismiss leaves Arjun's card as it was
  Scenario: Heard is per user
    Given Meera last heard a briefing at "17/12/2026 18:05"
    And Arjun last heard nothing
    When Meera opens the Jarvis panel at "18/12/2026 08:30"
    And Meera presses Dismiss on the card
    And Arjun opens the Jarvis panel
    Then the briefing card says "2 things since"
    And the briefing card lists "Call 4"
    And the briefing card lists "Anil Kulkarni"

  # E417 — Edge case: a second "brief me" in the same sitting still gives a brief (it used to say "Nothing new"), and the marker moves on
  Scenario: Second Brief me
    Given Meera last heard a briefing at "17/12/2026 18:05"
    And the brief of Demo Capital is busy
    When Meera starts a Jarvis sitting at "18/12/2026 08:31"
    And Jarvis calls read_briefing as "b1"
    And Jarvis calls read_briefing as "b2"
    Then the model hears the spoken verdict "Two things need you today."
    And Meera's briefing marker is "18/12/2026 08:31"

  # X402 — Error case: a large payment of 0 is refused and nothing is saved
  Scenario: Zero amount refused
    When Arjun saves the briefing switches "call_overdue, payment_large" with a large payment of "0"
    Then the page says "Large payment must be more than 0"
    And the briefing switches of Demo Capital are "call_overdue, payment_large" and the line is 10000000

  # (same rule as the scenario above) — a forged "through" in the future would hide events past the window: refused, marker unchanged
  Scenario: Dismiss reaching into the future
    Given Meera last heard a briefing at "17/12/2026 18:05"
    When Meera posts a dismiss reaching "20/12/2026 08:30"
    Then the request is refused as not valid
    And Meera's briefing marker is "17/12/2026 18:05"
