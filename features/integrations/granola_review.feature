@integrations @granola @integration_stubs
Feature: Granola — review the meetings CapHive was unsure about
  Granola Meetings lists every meeting by status. A person files a waiting one on the investors they choose, or discards
  it; an ignored one can be matched again. The same list is the Meetings tab of the connection in Settings › Integrations.
  Worked examples: openspec/changes/granola-notes-sync/business-rules.md § 3

  Background:
    Given Alpha Capital has Granola connected

  # H4 — Happy path: two investors on the meeting; both are ticked
  Scenario: H4 Two investors, filed to both
    Given Granola has the meeting "Co-invest sync" with "jane@acmepension.com, mark@acmepension.com"
    When Granola syncs
    Then the meeting "Co-invest sync" is to review because "several"
    And no note was imported
    When Priya opens Granola Meetings from the Stakeholders menu
    Then the row "Co-invest sync" says "More than one investor is on it" and suggests "Acme Pension, Acme Co-invest SPV"
    When they tick "Acme Pension, Acme Co-invest SPV" for "Co-invest sync" and click File
    Then they are told "Filed on Acme Pension and Acme Co-invest SPV."
    And the list no longer shows "Co-invest sync"
    And the counts are 0 to review, 1 filed, 0 ignored and 0 discarded
    And "Acme Pension" has 1 imported note
    And "Acme Co-invest SPV" has 1 imported note
    And the meeting "Co-invest sync" was filed by "Priya"

  # H5 — Happy path: only the company's domain matches; the person chooses in the popup
  Scenario: H5 Domain only, filed to one
    Given Granola has the meeting "Coffee with Tom" with "tom@bluewater.co"
    When Granola syncs
    And Priya opens Granola Meetings
    Then the row "Coffee with Tom" says "Only the email domain matches" and suggests "Bluewater FO"
    When they choose "Acme Pension" in the File popup for "Coffee with Tom"
    Then they are told "Filed on Acme Pension and Bluewater FO."
    And "Bluewater FO" has 1 imported note
    And the list no longer shows "Coffee with Tom"

  # E21 — Edge case: the connection's page in Integrations shows its meetings, and they can be filed there
  Scenario: E21 Meetings in Integrations
    Given Granola has the meeting "Co-invest sync" with "jane@acmepension.com, mark@acmepension.com"
    When Granola syncs
    And Priya opens the Meetings tab of the Granola connection in Integrations
    Then they see the meeting "Co-invest sync"
    When they tick "Acme Pension" for "Co-invest sync" and click File
    Then they are told "Filed on Acme Pension."
    And the list no longer shows "Co-invest sync"
    When they open the "Filed" tab
    Then they see the meeting "Co-invest sync"
    And "Acme Pension" has 1 imported note

  # E8 — Edge case: a discarded meeting stays discarded
  @rack_test
  Scenario: E8 Discard sticks
    Given Granola has the meeting "Co-invest sync" with "jane@acmepension.com, mark@acmepension.com"
    When Granola syncs
    And Priya opens Granola Meetings
    And they click "Discard" for "Co-invest sync"
    Then they are told "Meeting discarded. Nothing was filed."
    When the meeting "Co-invest sync" changes to "- New summary" in Granola
    And Granola syncs
    Then the meeting "Co-invest sync" is "Discarded"
    And no note was imported

  # E9 — Edge case: someone on an ignored meeting becomes a contact
  @rack_test
  Scenario: E9 Re-match
    Given Granola has the meeting "Pitch from Sam" with "sam@startup.io"
    When Granola syncs
    Then the meeting "Pitch from Sam" is "Ignored"
    Given "Sam" "Oduya" is added to "Bluewater FO" as an approved contact with "sam@startup.io"
    When Priya opens Granola Meetings
    And they open the "Ignored" tab
    And they click "Re-match" for "Pitch from Sam"
    Then they are told "Filed on Bluewater FO."
    And "Bluewater FO" has 1 imported note

  # Re-match all does the same for every ignored meeting, and leaves the unmatched ones ignored
  @rack_test
  Scenario: Re-match all
    Given Granola has the meeting "Pitch from Sam" with "sam@startup.io"
    And Granola has the meeting "Vendor call" with "sales@vendor.example"
    When Granola syncs
    Given "Sam" "Oduya" is added to "Bluewater FO" as an approved contact with "sam@startup.io"
    When Priya opens Granola Meetings
    And they open the "Ignored" tab
    And I click "Re-match all"
    Then the meeting "Pitch from Sam" is "Filed"
    And the meeting "Vendor call" is "Ignored"

  # E19 — Edge case: a waiting meeting is never filed by a sync
  @rack_test
  Scenario: E19 Waiting stays waiting
    Given Granola has the meeting "Co-invest sync" with "jane@acmepension.com, mark@acmepension.com"
    When Granola syncs
    And "mark@acmepension.com" is removed from the meeting "Co-invest sync" in Granola
    And Granola syncs
    Then no note was imported
    When Priya opens Granola Meetings
    Then the row "Co-invest sync" says "It matches one investor now" and suggests "Acme Pension"

  # X7 — Error case: Granola is disconnected
  @rack_test
  Scenario: X7 Connection gone
    Given Granola has the meeting "Pitch from Sam" with "sam@startup.io"
    When Granola syncs
    Given Granola was disconnected
    When they click "Re-match" for "Pitch from Sam"
    Then they are told "Reconnect Granola to do this."
    And the meeting "Pitch from Sam" is "Ignored"

  # X11 — Error case: File with nothing ticked
  Scenario: X11 Nothing ticked
    Given Granola has the meeting "Co-invest sync" with "jane@acmepension.com, mark@acmepension.com"
    When Granola syncs
    And Priya opens Granola Meetings
    And they untick everything for "Co-invest sync" and click File
    Then they are told "Choose at least one investor."
    And they see the meeting "Co-invest sync"
    And no note was imported

  # Query budget (design.md › Performance)
  @rack_test
  Scenario Outline: The <tab> list costs the same whatever its length
    Given 2 meetings wait for review, and one is filed
    Then Priya's "<tab>" list runs the same number of queries for 4 more meetings, at most 25

    Examples:
      | tab       |
      | To review |
      | Filed     |
