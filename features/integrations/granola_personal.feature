@integrations @granola @integration_stubs @rack_test
Feature: Granola — a partner's own connection
  A partner connects their own Granola from My profile. It reads their private notes too, takes over their meetings from
  the workspace, and only they and the company admins see it.
  Worked examples: openspec/changes/granola-notes-sync/business-rules.md § 5

  Background:
    Given Alpha Capital can use Granola

  # H1 — Happy path: Raj, who is not an admin, connects and manages his own Granola
  Scenario: H1 Raj connects his key
    Given Granola accepts the key "grn_live_raj_1a2b"
    When Raj connects Granola from My profile with the key "grn_live_raj_1a2b"
    Then they are told "Granola connected"
    And Raj's connection "Granola · Raj Menon" belongs to Raj and is "connected"
    And Raj can sync, pause, resume and disconnect it from its page

  # H8 — Happy path: his own key reads his private notes
  Scenario: H8 Private notes
    Given Raj has connected Granola too
    And Granola has Raj's meeting "Q3 check-in" with "jane@acmepension.com" and the private notes "Pushy on fees"
    When Raj's Granola syncs
    Then the note on "Acme Pension" says "Private notes"
    And the note on "Acme Pension" says "Pushy on fees"

  # E1 — Edge case: the workspace and Raj both read one meeting; there is one note, and Raj's version stays
  Scenario: E1 Same meeting, two keys
    Given Alpha Capital has Granola connected
    And Granola has Raj's meeting "Q3 check-in" with "raj@alphacap.com, jane@acmepension.com" and the private notes "Pushy on fees"
    When the workspace syncs
    Then the note on "Acme Pension" doesn't say "Pushy on fees"
    Given Raj has connected Granola too
    When Raj's Granola syncs
    Then the note on "Acme Pension" says "Pushy on fees"
    When the meeting "Q3 check-in" changes to "- Reaffirmed Fund IV" in Granola
    And the workspace syncs
    Then the note on "Acme Pension" is by "Raj Menon", dated "28/09/2026", with "Jane Doe", tagged "granola"
    And the note on "Acme Pension" says "Pushy on fees"
    When Raj's Granola syncs
    Then the note on "Acme Pension" says "Reaffirmed Fund IV"
    And the note on "Acme Pension" says "Pushy on fees"

  # E10 — Edge case: Raj sees his own meetings, a company admin sees everyone's
  Scenario: E10 Who sees which
    Given Alpha Capital has Granola connected
    And only the workspace has the meeting "Priya's call" with "jane@acmepension.com, mark@acmepension.com"
    And the workspace syncs
    And Raj has connected Granola too
    And Granola has Raj's meeting "Raj's call" with "jane@acmepension.com, mark@acmepension.com" and the private notes "x"
    When Raj's Granola syncs
    Then Raj sees 1 meeting to review
    And Priya sees 2 meetings to review

  # E20 — Edge case: the alert goes to the person whose key it is
  Scenario: E20 Alert goes to Raj
    Given Raj has connected Granola too
    And Raj's key is revoked
    When Raj's Granola syncs
    And Raj's Granola syncs
    Then "Raj" got 1 "needs_reconnect" alert about Granola
    And "Priya" got 0 "needs_reconnect" alerts about Granola

  # E23 — Edge case: Raj leaves the firm; his own Granola is not read any more, and an admin can disconnect it
  Scenario: E23 Raj has left the firm
    Given Raj has connected Granola too
    And Granola has Raj's meeting "Q3 check-in" with "jane@acmepension.com" and the private notes "Pushy on fees"
    And Raj has left the firm
    When Raj's Granola syncs
    Then the last sync "skipped" with "Raj Menon is not signed in to Alpha Capital at the moment"
    And no note was imported
    When Priya disconnects Raj's connection
    Then Raj's connection is disconnected and his key is gone

  # E25 — Edge case: Raj disconnects; the workspace takes over what waited in his connection, though nothing changed
  Scenario: E25 Workspace takes over from Raj
    Given Alpha Capital has Granola connected
    And Raj has connected Granola too
    And Granola has Raj's meeting "Raj's call" with "jane@acmepension.com, mark@acmepension.com" and the private notes "x"
    When Raj's Granola syncs
    And the workspace syncs
    And Priya disconnects Raj's connection
    And the workspace syncs
    Then the meeting "Raj's call" belongs to the workspace and waits for review

  # E27 — Edge case: the meeting moved to another day while only the workspace could read it; Raj's key then updates it
  Scenario: E27 Moved while Raj was away
    Given Alpha Capital has Granola connected
    And Raj has connected Granola too
    And Granola has Raj's meeting "Q3 check-in" with "jane@acmepension.com" and the private notes "Pushy on fees"
    When Raj's Granola syncs
    And Priya disconnects Raj's connection
    And the meeting "Q3 check-in" moves to "29/09/2026" in Granola
    And the workspace syncs
    Then the note on "Acme Pension" is dated "28/09/2026"
    Given Raj has connected Granola too
    When Raj's new Granola connection syncs
    Then the note on "Acme Pension" is dated "29/09/2026"
    And the note on "Acme Pension" says "Pushy on fees"

  # E28 — Edge case: Raj's user was deleted, not only switched off
  Scenario: E28 Raj's user deleted
    Given Raj has connected Granola too
    And Granola has Raj's meeting "Q3 check-in" with "jane@acmepension.com" and the private notes "Pushy on fees"
    And Raj's user was deleted
    When Raj's Granola syncs
    Then the last sync "skipped" with "is not signed in to Alpha Capital at the moment"
    And no note was imported
