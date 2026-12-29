@integrations @granola @integration_stubs @rack_test
Feature: Granola — changes in Granola, and a connection that stops working
  A note follows its meeting in Granola until someone edits or deletes it in CapHive. When Granola refuses the key or
  stays down, the firm's admins are told once.
  Worked examples: openspec/changes/granola-notes-sync/business-rules.md § 4

  Background:
    Given Alpha Capital has Granola connected
    And Granola has the meeting "Q3 check-in" with "raj@alphacap.com, jane@acmepension.com" saying "- Reaffirmed Fund III"
    And Granola syncs

  # H6 — Happy path: nobody edited the note, so it follows Granola
  Scenario: H6 Note follows Granola
    When the meeting "Q3 check-in" changes to "- Reaffirmed Fund III and IV" in Granola
    And Granola syncs
    Then the note on "Acme Pension" says "Reaffirmed Fund III and IV"
    And the last sync read 1, wrote 1 and skipped 0
    And the last interaction with "Acme Pension" is "28/09/2026"

  # E6 — Edge case: a note someone edited is theirs
  Scenario: E6 Edited note protected
    When Priya adds "Follow up in Nov" to the note on "Acme Pension"
    And the meeting "Q3 check-in" changes to "- Reaffirmed Fund III and IV" in Granola
    And Granola syncs
    Then the note on "Acme Pension" says "Follow up in Nov"
    And the note on "Acme Pension" doesn't say "Fund III and IV"
    And the last sync read 1, wrote 0 and skipped 1

  # E7 — Edge case: a deleted note doesn't come back
  Scenario: E7 Deleted note stays deleted
    When Priya deletes the note on "Acme Pension"
    And the meeting "Q3 check-in" changes to "- Reaffirmed Fund III and IV" in Granola
    And Granola syncs
    Then no note was imported
    And the last sync read 1, wrote 0 and skipped 1

  # X4 — Error case: the key is revoked; after reconnecting, what was missed is read
  Scenario: X4 Key revoked, reconnected
    Given Granola answers "refused" from now on
    When Granola syncs again 15 minutes later
    And Granola syncs again 15 minutes later
    Then the Granola connection is "needs_reconnect"
    And "Priya" got 1 "needs_reconnect" alert about Granola
    Given Granola has the meeting "Family office lunch" with "ann@bluewater.co"
    And the meeting "Family office lunch" changes to "- New mandate" in Granola
    When Priya reconnects Granola with a valid key
    Then the Granola connection is "connected"
    And "Bluewater FO" has 1 imported note
    And the meeting "Q3 check-in" was fetched 1 time

  # X5 — Error case: Granola is down for a day
  Scenario: X5 Down for a day
    Given Granola answers "unavailable" from now on
    When Granola syncs
    Then the Granola connection is "connected"
    When Granola syncs again 1500 minutes later
    And Granola syncs again 15 minutes later
    Then the Granola connection is "sync_failing"
    And "Priya" got 1 "sync_failing" alert about Granola

  # X12 — Error case: Granola says why it refuses
  Scenario: X12 Subscription lapsed
    Given the workspace's Granola subscription lapses
    When Granola syncs
    Then the last sync "failed" with "Granola says the workspace's subscription is not active"
    And the Granola connection is "needs_reconnect"
    And Priya sees on the connection page "Granola says the workspace's subscription is not active"

  # E24 — Edge case: the note's contact is not at the investor any more; the note stays and the sync goes on
  Scenario: E24 Contact has left the investor
    Given Jane is no longer a contact of "Acme Pension"
    When the meeting "Q3 check-in" changes to "- Reaffirmed Fund III and IV" in Granola
    And Granola syncs
    Then the note on "Acme Pension" doesn't say "Fund III and IV"
    And the last sync read 1, wrote 0 and skipped 1
    And the last sync "succeeded" and moved the read point

  # E26 — Edge case: someone corrected the note's date only
  Scenario: E26 Corrected date kept
    Given Priya corrected the date of the note on "Acme Pension" to "25/09/2026"
    When the meeting "Q3 check-in" changes to "- Reaffirmed Fund III and IV" in Granola
    And Granola syncs
    Then the note on "Acme Pension" is dated "25/09/2026"

  # X15 — Error case: Granola's answer can't be read; nothing is skipped over
  Scenario: X15 Unreadable answer
    When Granola answers a list with "<html>oops</html>" and then syncs
    Then the read point has not moved
