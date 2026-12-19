# add-jarvis-console (Phase 6) — Settings › Jarvis activity (who asked what, what was read) and "how do you know".
# Business rules: openspec/changes/add-jarvis-console/business-rules.md § 7 (H115–H117, E165–E175). X125–X130 are in
# features/security/jarvis_console_isolation.feature. Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis activity

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera is only an employee
    And "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"

  # H115 — Happy path: an admin sees the firm's turns, newest first, with cards that count exactly those turns
  Scenario: Admin sees the firm
    Given Demo Capital's Jarvis activity this week
    When Arjun opens Jarvis activity
    Then the activity list has 5 rows
    And the activity list reads, newest first:
      | list the funds      |
      | show Fund III       |
      | who is late         |
      | undrawn on fund two |
      | compare revenue     |
    And the activity screen has a Person filter
    And the activity cards read Turns 5, Flagged figures 1, Lookups refused or failed 1 and Median first word "2.5 s"

  # H116 — Happy path: one turn with its split timings, its lookups and its figure notes
  Scenario: Turn detail
    Given Meera's turn 3 with split timings and figure notes
    When Arjun opens that turn
    Then the turn page shows the texts, the input "Voice" and the house rules version 1
    And the timing bar shows "1.2 s", "0.4 s" and "0.8 s"
    And the turn page lists the lookup "list_capital_remittances" with 7 rows, outcome "Read", took "120 ms" and size "2 KB"
    And the turn page shows the figure note "4.2 crore"

  # E442 — CFO review B4: a table Jarvis put on screen is listed on the turn page as a screen action, not as something it read
  Scenario: Screen action on the turn page
    Given Meera's turn 3 with split timings and figure notes
    And that turn also put a table on screen
    When Arjun opens that turn
    Then the turn page lists the screen action "show_table" as "Shown on screen"

  # H121 — Happy path: a turn's page shows the whole sitting it belongs to, in order, this turn marked (owner, 2026-12-18)
  Scenario: The conversation around a turn
    Given Meera's turn 3 with split timings and figure notes
    And Meera's turns 1 and 2 earlier in the same sitting
    When Arjun opens that turn
    Then the conversation lists turns 1, 2 and 3 in order, with turn 3 marked as this turn
    And the conversation shows "You said: which funds do we have" and "Jarvis: Two funds, Fund I and Fund II"
    And the conversation shows the lookup "list_capital_remittances" under turn 3
    And the conversation's rows are text with an "Open turn ›" link on the other turns only

  # H117 — Happy path: "how do you know" shows the lookups the server recorded for the previous turn
  Scenario: Show the evidence
    Given Meera has started Jarvis
    And Meera's turn 4 read the lookups "fc_1" and "fc_2"
    When Meera's model asks how it knows in turn 5
    Then Jarvis answers 200
    And the screen shows an evidence card with 2 lookups and a link to turn 4 in Jarvis activity
    And the answer for the model says "evidence shown"
    And the explanation was not counted or recorded

  # E165 — Edge case: a GP user sees only their own turns, and no Person filter
  Scenario: User sees their own
    Given Demo Capital's Jarvis activity this week
    When Meera opens Jarvis activity
    Then the activity list has 3 rows
    And the activity screen has no Person filter

  # E166 — Edge case: the figure check filter narrows the list and the cards together
  Scenario: Filters and cards
    Given Demo Capital's Jarvis activity this week
    When Arjun opens Jarvis activity
    And Arjun chooses "Not found" in "figure_check" and applies the filter
    Then the activity list has 1 rows
    And the activity cards read Turns 1 and Flagged figures 1

  # E167 — Edge case: only the turn that had a refused or failed lookup
  Scenario: Lookups filter
    Given Demo Capital's Jarvis activity this week
    When Arjun opens Jarvis activity
    And Arjun chooses "Refused or failed" in "lookups" and applies the filter
    Then the activity list has 1 rows
    And the activity list reads, newest first:
      | show Fund III |

  # E168 — Edge case: typed turns only
  Scenario: Input filter
    Given Demo Capital's Jarvis activity this week
    And Meera's typed turn "how much is outstanding" is recorded
    When Arjun opens Jarvis activity
    And Arjun chooses "Typed" in "input_mode" and applies the filter
    Then the activity list has 1 rows
    And the activity list reads, newest first:
      | how much is outstanding |

  # E169 — Edge case: a words search finds turns whose heard or spoken text contains them
  Scenario: Text search
    Given Demo Capital's Jarvis activity this week
    When Arjun opens Jarvis activity
    And Arjun searches the words "revenue"
    Then the activity list has 1 rows

  # E170 — Edge case: a period before the retention cut-off is shortened, and the screen says so
  Scenario: Before the retention cut-off
    Given the clock reads "18/12/2026 10:00"
    And Demo Capital's Jarvis retention is 90 days
    When Arjun opens Jarvis activity from "01/01/2026"
    Then the activity screen says "Jarvis keeps records for 90 days; showing from 19/09/2026."

  # E171 — Edge case: nothing in the period
  Scenario: Empty period
    When Arjun opens Jarvis activity
    Then the activity screen says "No Jarvis activity in this period."

  # E172 — Edge case: the screens cost the same number of queries however many rows
  Scenario: Query budget
    Given Meera has 25 turns this week
    Then the activity list costs the same number of queries with 60 turns as with 25
    And a turn page costs the same number of queries with 10 lookups as with 2

  # E173 — Edge case: 26 turns make two pages
  Scenario: Paging
    Given Meera has 26 turns this week
    When Arjun opens Jarvis activity
    Then the activity list has 25 rows
    When Arjun opens page 2
    Then the activity list has 1 rows

  # E174 — Edge case: Jarvis switched off, records still within retention: the screen and rows stay
  Scenario: Switched off with records
    Given Demo Capital's Jarvis activity this week
    And Jarvis is switched off for Demo Capital but its records remain
    When Arjun opens Jarvis activity
    Then the activity list has 5 rows

  # E175 — Edge case: the first turn has nothing to explain
  Scenario: Nothing to explain
    Given Meera has started Jarvis
    When Meera's model asks how it knows in a first turn
    Then the answer has no card and the model hears "no lookups in the previous answer"
