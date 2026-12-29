@integrations @granola @integration_stubs @rack_test
Feature: Granola — read, match and file meetings
  Every 15 minutes new and changed meetings are read. A meeting with one known investor becomes a note on that investor;
  one CapHive is unsure about waits for a person; the rest are ignored.
  Worked examples: openspec/changes/granola-notes-sync/business-rules.md § 2

  Background:
    Given Alpha Capital has Granola connected

  # H2 — Happy path: one investor on the meeting, so it is filed
  Scenario: H2 One investor, filed
    Given Granola has the meeting "Q3 check-in" with "raj@alphacap.com, jane@acmepension.com" saying "- Reaffirmed **Fund III**"
    When Granola syncs
    Then "Acme Pension" has 1 imported note
    And the note on "Acme Pension" is by "Raj Menon", dated "28/09/2026", with "Jane Doe", tagged "granola"
    And the note on "Acme Pension" says "Reaffirmed Fund III"
    And the note on "Acme Pension" links to the meeting "Q3 check-in" in Granola
    And the last interaction with "Acme Pension" is "28/09/2026"
    And the last sync read 1, wrote 1 and skipped 0
    And "Raj" sees the note on the "Acme Pension" page with "Reaffirmed Fund III"

  # H3 — Happy path: nothing new, so nothing is fetched or written
  Scenario: H3 Nothing new
    Given Granola has the meeting "Q3 check-in" with "raj@alphacap.com, jane@acmepension.com"
    When Granola syncs
    And Granola syncs again 15 minutes later
    Then "Acme Pension" has 1 imported note
    And the meeting "Q3 check-in" was fetched 1 time
    And the last sync read 0, wrote 0 and skipped 0

  # E2 — Edge case: only the firm's own people
  Scenario: E2 Only staff
    Given Granola has the meeting "Partners' meeting" with "raj@alphacap.com, priya@alphacap.com" saying "Confidential pipeline"
    When Granola syncs
    Then the meeting "Partners' meeting" is "Ignored"
    And nothing of the summary "Confidential pipeline" is kept for "Partners' meeting"
    And no note was imported

  # E3 — Edge case: a public email domain says nothing about the investor
  Scenario: E3 Public domain
    Given an investor "Family Trust" has the primary email "trust@gmail.com"
    And Granola has the meeting "Intro" with "stranger@gmail.com"
    When Granola syncs
    Then the meeting "Intro" is "Ignored"

  # E4 — Edge case: an old meeting never moves the last interaction back
  Scenario: E4 Old meeting
    Given the last interaction with "Acme Pension" was "20/09/2026"
    And Granola has the meeting "Summer catch-up" of "2026-08-01" with "jane@acmepension.com"
    When Granola syncs
    Then "Acme Pension" has 1 imported note
    And the last interaction with "Acme Pension" is "20/09/2026"

  # E5 — Edge case: the meeting's owner has no CapHive login
  Scenario: E5 Owner has no login
    Given Granola has the meeting "Advisor call" owned by "advisor@consult.io" with "jane@acmepension.com"
    When Granola syncs
    Then the note on "Acme Pension" is by "Priya Nair", dated "28/09/2026", with "Jane Doe", tagged "granola"
    And the note on "Acme Pension" says "advisor@consult.io"

  # E13 — Edge case: the author couldn't add this note by hand
  Scenario: E13 Author can't open the investor
    Given "Raj" can't open "Acme Pension"
    And Granola has the meeting "Q3 check-in" with "raj@alphacap.com, jane@acmepension.com"
    When Granola syncs
    Then the meeting "Q3 check-in" is to review because "no_access"
    And no note was imported

  # E14 — Edge case: a stakeholder merged into another is not used
  Scenario: E14 Merged stakeholder
    Given an investor "Acme Old - Defunct/Inactive" has the primary email "old@acme.org"
    And Granola has the meeting "Old friends" with "old@acme.org"
    When Granola syncs
    Then the meeting "Old friends" is "Ignored"

  # E15 — Edge case: a meeting made before the 90 days is not read, even when it is edited today
  Scenario: E15 Older meeting edited
    Given the meeting "New year plans" was made on "2026-01-01" and edited today
    When Granola syncs
    Then the meeting "New year plans" isn't held
    And no note was imported

  # E16 — Edge case: more meetings than one sync reads
  Scenario: E16 Large first sync
    Given Granola has 5 meetings with Jane and a sync reads at most 2
    When Granola syncs
    Then the last sync "succeeded" with "More to read at the next sync"
    When Granola syncs 2 times
    Then 5 meetings are held, each with one note

  # E17 — Edge case: HTML in a summary is shown as text
  Scenario: E17 HTML in a summary
    Given Granola has the meeting "Q3 check-in" with "jane@acmepension.com" saying "Hello <script>alert(1)</script> [click](javascript:alert(2)) ![x](https://evil.example/p.png)"
    When Granola syncs
    Then the note on "Acme Pension" says "<script>alert(1)</script>"
    And the note on "Acme Pension" has no script and no unsafe link

  # E18 — Edge case: disconnected and connected again
  Scenario: E18 Connected again
    Given Granola has the meeting "Q3 check-in" with "raj@alphacap.com, jane@acmepension.com"
    When Granola syncs
    And Priya disconnects Granola and connects it again
    And Granola syncs
    Then "Acme Pension" has 1 imported note
    And the meeting "Q3 check-in" is "Filed"

  # X10 — Error case: one meeting that can't be saved doesn't stop the other, and is tried again
  Scenario: X10 One meeting fails
    Given Granola has the meeting "Q3 check-in" with "jane@acmepension.com"
    And Granola has the meeting "Family office lunch" with "ann@bluewater.co"
    When saving a note fails once while Granola syncs, for the meeting "Q3 check-in"
    Then the last sync "failed" with "1 meeting couldn't be saved"
    And "Bluewater FO" has 1 imported note
    And the meeting "Q3 check-in" isn't held
    When Granola syncs again 15 minutes later
    Then "Acme Pension" has 1 imported note
    And "Bluewater FO" has 1 imported note

  # Query budget (design.md › Performance): each new meeting costs the same, however many investors the firm has
  Scenario: Reading a meeting stays inside its query budget
    Given Granola has the meeting "Q3 check-in" with "raj@alphacap.com, jane@acmepension.com"
    And Granola has the meeting "Family office lunch" with "ann@bluewater.co"
    And Granola has the meeting "Co-invest sync" with "jane@acmepension.com, mark@acmepension.com"
    Then reading a meeting takes at most 40 queries
