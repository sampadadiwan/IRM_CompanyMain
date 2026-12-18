# add-jarvis-console (owner, 2026-12-18) — each turn keeps the tables and charts Jarvis put on screen, as they were then, and Jarvis
# activity shows them under the turn. Business rules: openspec/changes/add-jarvis-console/business-rules.md § 11
# (H160–H162, E200–E207, X150, X151). Gemini is never called.
@jarvis @ai @rack_test
Feature: Jarvis screen snapshots

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis on
    And Meera is only an employee
    And "Arjun Mehta" is a Jarvis firm admin at "Demo Capital"
    And Meera has started Jarvis
    And Meera's lookup "fc_1" of "list_capital_remittances" holds:
      | investor            | capital_call | call_amount     |
      | Kotak Family Office | Call 4       | ₹1,10,00,000.00 |
      | Arora Holdings      | Call 4       | ₹85,00,000.00   |

  # H160 — Happy path: a table and a chart drawn in turn 2 are kept with the turn and shown as they were, not run again
  Scenario: Table and chart kept with the turn
    When Jarvis shows the table of "fc_1" with the columns "investor, call_amount" in turn 2
    And Jarvis draws a "bar" chart of "fc_1" with x "investor" and y "call_amount" in turn 2
    And the browser reports turn 2 with:
      """
      {"heard_text": "who is late", "spoken_text": "Two investors are late"}
      """
    Then Meera's turn 2 has a screen snapshot of "table, chart"
    When Meera's lookup "fc_1" of "list_capital_remittances" is replaced by:
      | investor | capital_call | call_amount |
      | Nair Trust | Call 9 | ₹1.00 |
    And Arjun opens Meera's turn 2 in Jarvis activity
    Then the conversation shows the saved table with "Kotak Family Office" and "₹1,10,00,000.00" and no "Nair Trust"
    And the conversation shows a saved bar chart of 2 investors
    And the turn page itself shows the table open

  # H161 — Happy path: the turn page and the Conversation card show the snapshot under the right turn only
  Scenario: Under the turn that drew it
    Given Meera's turn 1 asked "list the funds" and Jarvis said "Two funds" with nothing on screen
    When Jarvis shows the table of "fc_1" with the columns "investor" in turn 2
    And the browser reports turn 2 with:
      """
      {"heard_text": "who is late", "spoken_text": "Two investors"}
      """
    And Arjun opens Meera's turn 1 in Jarvis activity
    Then turn 1 of the conversation has no saved screen
    And turn 2 of the conversation has a saved table toggle

  # H162 — Happy path: a comparison and headline tiles are kept too and drawn again by their own partials
  Scenario: Comparison and tiles
    When Jarvis shows a comparison of "fc_1" by "investor" across "capital_call" of "call_amount"
    And Jarvis shows tiles:
      | label          | call_ref | column | pick  |
      | Late investors | fc_1     |        | count |
    And the browser reports turn 1 with:
      """
      {"heard_text": "compare", "spoken_text": "Here"}
      """
    Then Meera's turn 1 has a screen snapshot of "pivot, tiles"
    When Arjun opens Meera's turn 1 in Jarvis activity
    Then the saved comparison lists "Kotak Family Office"
    And the saved tiles show "Late investors"

  # E200 — Edge case: 312 rows were found, 50 were on screen: the snapshot holds the 50 and says how many more
  Scenario: Fifty rows and a count
    Given Meera's lookup "fc_big" of "list_capital_remittances" holds 312 rows
    When Jarvis shows the table of "fc_big" with the columns "investor, call_amount" in turn 1
    And the browser reports turn 1 with:
      """
      {"heard_text": "everything", "spoken_text": "Lots"}
      """
    Then Meera's turn 1 snapshot holds a table of 50 rows that says "and 262 more"

  # E201 — Edge case: a snapshot never passes 64 KB; rows are trimmed and the count of the missing ones grows
  Scenario: Size cap
    Given Meera's lookup "fc_wide" of "list_capital_remittances" holds 60 rows of about 3 KB each
    When Jarvis shows the table of "fc_wide" with the columns "investor, note" in turn 1
    And the browser reports turn 1 with:
      """
      {"heard_text": "wide", "spoken_text": "Wide"}
      """
    Then Meera's turn 1 snapshot is under 64 KB
    And Meera's turn 1 snapshot table says it left rows out

  # E202 — Edge case: a second chart in the same turn replaces the first (the panel does the same); the table stays
  Scenario: Second chart replaces the first
    When Jarvis shows the table of "fc_1" with the columns "investor" in turn 1
    And Jarvis draws a "bar" chart of "fc_1" with x "investor" and y "call_amount" in turn 1
    And Jarvis draws a "line" chart of "fc_1" with x "investor" and y "call_amount" in turn 1
    And the browser reports turn 1 with:
      """
      {"heard_text": "x", "spoken_text": "y"}
      """
    Then Meera's turn 1 has a screen snapshot of "table, chart"

  # E203 — Edge case: a turn that drew nothing keeps no snapshot and shows no toggle
  Scenario: Nothing drawn
    When the browser reports turn 1 with:
      """
      {"heard_text": "hello", "spoken_text": "Hello"}
      """
    Then Meera's turn 1 has no screen snapshot

  # E204 — Edge case: the answer's tail reported later is added to the same turn; the screen snapshot stays
  Scenario: Tail of an answer
    When Jarvis shows the table of "fc_1" with the columns "investor" in turn 1
    And the browser reports turn 1 with:
      """
      {"heard_text": "who", "spoken_text": "Two investors, with a"}
      """
    And the browser reports turn 1 with:
      """
      {"heard_text": "who", "spoken_text": "Two investors, with a total of 1.95 crore rupees"}
      """
    Then Meera's session has 1 turns
    And Meera's turn 1 was recorded as saying "Two investors, with a total of 1.95 crore rupees"
    And Meera's turn 1 has a screen snapshot of "table"

  # E205 — Edge case: a turn the user cut off is shown as Interrupted, not as "no answer recorded"
  Scenario: Interrupted turn
    When the browser reports turn 1 with:
      """
      {"heard_text": "who is late", "spoken_text": "", "outcome": "interrupted"}
      """
    And Arjun opens Meera's turn 1 in Jarvis activity
    Then the conversation says turn 1 was "Interrupted"
    And the conversation does not say "no answer recorded"

  # E206 — Edge case: the snapshot is deleted with its turn by the nightly retention job
  Scenario: Retention removes the snapshot
    Given Meera has a turn with a saved table 91 days old and one 89 days old
    When the Jarvis retention job runs
    Then the saved table of the 91 day old turn is gone and that of the 89 day old turn is kept

  # X150 — Error case: the browser cannot supply the snapshot; only what the server drew is kept
  Scenario: Forged snapshot
    When the browser reports turn 1 with:
      """
      {"heard_text": "x", "spoken_text": "y", "screen_snapshot": {"items": [{"kind": "table", "locals": {"header": "<script>alert(1)</script>"}}]}}
      """
    Then Meera's turn 1 has no screen snapshot

  # X151 — Error case: markup in a snapshot is drawn as text; only whoever can see the turn sees it
  Scenario: Only those who can see the turn
    Given Arjun has a turn with a saved table naming "<img src=x onerror=alert(1)>"
    When Meera opens Arjun's turn by its address
    Then the activity screen says it was not found
    When Arjun opens his own saved turn
    Then the saved table shows "<img src=x onerror=alert(1)>" as text and has no img element

  # E207 — Edge case: the turn page costs the same number of queries with or without snapshots on the sitting's turns
  Scenario: Query budget
    Then a turn page costs the same number of queries with 1 snapshot as with 6
