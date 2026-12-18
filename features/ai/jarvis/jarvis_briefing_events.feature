# add-jarvis-wow Phase 1 — noticing briefing events. A 15-minute sweep writes a REFERENCE (kind, record, time, never a figure or a
# name) for each overdue call, expired KYC, large payment and batch of new documents at firms that switched that kind on.
# Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 1 (H401–H404, E401–E410, X401). No Gemini, no panel.
@jarvis @ai @rack_test
Feature: Jarvis briefing events

  Background:
    Given "Demo Capital" has Jarvis on
    And the clock reads "18/12/2026 00:00"

  # H401, H403
  Scenario: Overdue call and expired KYC noticed once
    Given "Demo Capital" switches on the briefings "call_overdue, kyc_expired"
    And "Demo Capital" has "Call 4" due "17/12/2026" with 42000000 outstanding
    And "Demo Capital" has a KYC for "Bhavna Shah" that expires on "17/12/2026"
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 00:15"
    Then the sweep inserted 2
    And "Demo Capital" has a "call_overdue" briefing event for "Call 4" that occurred "18/12/2026 00:00"
    And "Demo Capital" has a "kyc_expired" briefing event for "Bhavna Shah KYC" that occurred "18/12/2026 00:00"
    And the briefing events of "Demo Capital" hold references only

  # H402 — Anil's 1.10 Cr is at or above the line, Gita's 10 lakh is not
  Scenario: Large payment noticed
    Given "Demo Capital" switches on the briefings "payment_large"
    And the large payment line of "Demo Capital" is 10000000
    And "Demo Capital" has "Call 4" due "17/12/2026" with 42000000 outstanding
    And "Anil Kulkarni" paid 11000000 on "Call 4" dated "18/12/2026", entered at "18/12/2026 08:12"
    And "Gita Nair" paid 1000000 on "Call 4" dated "18/12/2026", entered at "18/12/2026 08:12"
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 08:15"
    Then the sweep inserted 1
    And "Demo Capital" has a "payment_large" briefing event for "payment of Anil Kulkarni on 18/12/2026" that occurred "18/12/2026 08:12"
    And "Demo Capital" has 1 briefing events

  # H404 — nine uploads in forty minutes are one line
  Scenario: Documents grouped per record and hour
    Given "Demo Capital" switches on the briefings "documents_added"
    And the briefing sweep of "Demo Capital" last ran at "18/12/2026 09:00"
    And 9 documents were added to "Fund II" of "Demo Capital" between "18/12/2026 10:00" and "18/12/2026 10:40"
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 10:45"
    Then the sweep inserted 1
    And "Demo Capital" has 1 "documents_added" briefing events
    And "Demo Capital" has a "documents_added" briefing event for "Fund II" that occurred "18/12/2026 10:40"

  # E401 — the sweep runs again at 00:30 and 00:45
  Scenario: Re-run records nothing new
    Given "Demo Capital" switches on the briefings "call_overdue, kyc_expired"
    And "Demo Capital" has "Call 4" due "17/12/2026" with 42000000 outstanding
    And "Demo Capital" has a KYC for "Bhavna Shah" that expires on "17/12/2026"
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 00:15"
    And the briefing sweep of "Demo Capital" runs at "18/12/2026 00:30"
    Then the sweep inserted 0
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 00:45"
    Then the sweep inserted 0
    And "Demo Capital" has 2 briefing events

  # E402, E403 — the line is "from", so exactly on it counts and one rupee below does not
  Scenario Outline: Payment at the line and a rupee below
    Given "Demo Capital" switches on the briefings "payment_large"
    And the large payment line of "Demo Capital" is 10000000
    And "Demo Capital" has "Call 4" due "17/12/2026" with 42000000 outstanding
    And "Anil Kulkarni" paid <amount> on "Call 4" dated "18/12/2026", entered at "18/12/2026 08:12"
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 08:15"
    Then "Demo Capital" has <events> briefing events

    Examples:
      | amount   | events |
      | 10000000 | 1      |
      | 9999999  | 0      |

  # E404 — entered today: dated 16/12 (two days back) counts, 15/12 (three days back) is history
  Scenario: Backdated payments are not news
    Given "Demo Capital" switches on the briefings "payment_large"
    And the large payment line of "Demo Capital" is 10000000
    And "Demo Capital" has "Call 4" due "17/12/2026" with 42000000 outstanding
    And "Anil Kulkarni" paid 20000000 on "Call 4" dated "16/12/2026", entered at "18/12/2026 08:12"
    And "Bhavna Shah" paid 20000000 on "Call 4" dated "15/12/2026", entered at "18/12/2026 08:12"
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 08:15"
    Then the sweep inserted 1
    And "Demo Capital" has a "payment_large" briefing event for "payment of Anil Kulkarni on 16/12/2026" that occurred "18/12/2026 08:12"
    And "Demo Capital" has no "payment_large" briefing event for "payment of Bhavna Shah on 15/12/2026"

  # E405 — 40 notices generated from a template, a template, a Generated download and an AML report
  Scenario: Generated and template documents ignored
    Given "Demo Capital" switches on the briefings "documents_added"
    And the briefing sweep of "Demo Capital" last ran at "18/12/2026 08:00"
    And "Demo Capital" has "Call 4" due "17/12/2026" with 42000000 outstanding
    And 40 notices were generated from a template on "Call 4" of "Demo Capital", a template was added to "Fund II" and a data download was tagged Generated
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 10:00"
    Then the sweep inserted 0
    And "Demo Capital" has 0 briefing events

  # E406 — due today is not late yet; a fully collected call is not owed
  Scenario: Due today or paid up is not overdue
    Given "Demo Capital" switches on the briefings "call_overdue"
    And "Demo Capital" has "Call 5" due "18/12/2026" with 1000000 outstanding
    And "Demo Capital" has "Call 3" due "10/12/2026", fully collected
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 00:15"
    Then the sweep inserted 0

  # E407 — documents are off at Demo Capital; Eastgate has no Jarvis although its overdue call is switched on
  Scenario: Kind switched off, firm without Jarvis
    Given "Demo Capital" switches on the briefings "call_overdue"
    And the briefing sweep of "Demo Capital" last ran at "18/12/2026 08:00"
    And 9 documents were added to "Fund II" of "Demo Capital" between "18/12/2026 10:00" and "18/12/2026 10:40"
    And "Eastgate" has no Jarvis
    And "Eastgate" switches on the briefings "call_overdue"
    And "Eastgate" has "Call 1" on "Fund E" due "17/12/2026" with 5000000 outstanding
    When the briefing sweep job runs at "18/12/2026 10:45"
    Then "Demo Capital" has 0 briefing events
    And "Eastgate" has 0 briefing events

  # E408 — Fund III's call fell due 10/12, more than 7 days ago
  Scenario: Outside the 7-day window
    Given "Demo Capital" switches on the briefings "call_overdue"
    And "Demo Capital" has "Call 2" on "Fund III" due "10/12/2026" with 5000000 outstanding
    And "Demo Capital" has "Call 4" on "Fund II" due "11/12/2026" with 5000000 outstanding
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 00:15"
    Then the sweep inserted 1
    And "Demo Capital" has no "call_overdue" briefing event for "Call 2"
    And "Demo Capital" has a "call_overdue" briefing event for "Call 4" that occurred "12/12/2026 00:00"

  # E409 — 230 qualifying payments in one import: 200 now, the rest on the next runs, nothing lost and nothing doubled.
  # The query budget (8) is the sweep of one firm with all four kinds on.
  Scenario: 200 per firm per run, and the next run continues
    Given "Demo Capital" switches on the briefings "call_overdue, kyc_expired, payment_large, documents_added"
    And the large payment line of "Demo Capital" is 10000000
    And "Demo Capital" has "Call 4" due "17/12/2026" with 42000000 outstanding
    And the briefing sweep of "Demo Capital" last ran at "18/12/2026 08:00"
    And 230 payments of 20000000 on "Call 4", entered one second apart from "18/12/2026 08:05"
    And sweep warnings are being collected
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 08:20" counting queries
    Then the sweep inserted 200
    And the sweep was capped
    And the sweep used at most 8 queries
    And "Demo Capital" has 200 briefing events
    And a warning names "Demo Capital" and 231 events
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 08:35"
    Then "Demo Capital" has 231 briefing events
    And "Demo Capital" has 230 "payment_large" briefing events

  # E410 — kept 7 days: 11/12 08:00 goes at the nightly job on 18/12, 12/12 08:00 stays
  Scenario: Events kept 7 days
    Given a briefing event of "Demo Capital" that occurred "11/12/2026 08:00"
    And a briefing event of "Demo Capital" that occurred "12/12/2026 08:00"
    When the nightly Jarvis retention job runs at "18/12/2026 21:30"
    Then "Demo Capital" has 1 briefing events

  # The cursor is bookkeeping: the rules history (what a firm admin changed) never shows it
  Scenario: The sweep's cursor is not a rules change
    Given "Demo Capital" switches on the briefings "call_overdue"
    And the rules history of "Demo Capital" is remembered
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 00:15"
    Then the briefing sweep of "Demo Capital" moved its cursor
    And the rules history of "Demo Capital" is unchanged

  # X401 — Demo Capital's sweep raises; Northwind still gets its events; Demo Capital's cursor stays so the next run retries
  Scenario: One firm failing does not stop the others
    Given "Northwind Capital" has Jarvis on
    And "Demo Capital" switches on the briefings "call_overdue"
    And "Northwind Capital" switches on the briefings "call_overdue"
    And "Northwind Capital" has "Call 2" on "Fund N" due "17/12/2026" with 5000000 outstanding
    And the cursor of "Demo Capital" is remembered
    And the briefing sweep of "Demo Capital" fails
    When the briefing sweep job runs at "18/12/2026 00:15"
    Then "Northwind Capital" has 1 briefing events
    And the failure of "Demo Capital" was reported once with its firm id
    And the briefing sweep of "Demo Capital" has not moved its cursor

  # Task 1.4 — the demo firm: Fund IX with an overdue Call 1, Bhavna Shah's expired KYC, three kinds switched on; seeded twice = one copy
  Scenario: Demo seed twice
    When the Jarvis demo seed runs twice
    Then the demo firm has one Fund IX, one expired KYC for "Bhavna Shah" and the briefings "call_overdue, kyc_expired, payment_large" on
    When the briefing sweep of "Demo Capital" runs at "18/12/2026 00:15"
    Then "Demo Capital" has 1 "kyc_expired" briefing events
    And "Demo Capital" has 1 "call_overdue" briefing events
