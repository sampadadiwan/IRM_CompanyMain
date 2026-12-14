@documents
Feature: Reading stats in the document viewer
  The viewer times each page while it is on screen with the tab in front and sends the seconds to
  CapHive, which keeps one running total per reader per page. The owning firm's staff see who read
  which pages on the Viewed By tab; outside readers are told their reading is visible.
  openspec/changes/pdf-viewer-enhancements/business-rules.md § 2

  Background:
    Given Golden Capital has the 12-page LPA uploaded by Meera, with Arjun and Ravi on staff
    And Sunrise Family Office has an investor user Priya
    And the LPA is public

  # H7 — Happy path: time on a page adds up across updates and visits
  Scenario: Priya's time on page 6 adds up
    When Priya reads for "6=60"
    And Priya reads for "6=60"
    And Priya reads for "6=60"
    And Priya reads for "6=60"
    And Priya reads for "6=10"
    Then the request is answered with status 204
    And Priya's reading of page 6 totals 250 seconds

  # H8 — Happy path: a link reader is recorded under the link, from the reading token alone
  Scenario: The link reader's reading is recorded against the link
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    When the link reader reads for "1=30"
    Then the request is answered with status 204
    And the link reader's reading of page 1 totals 30 seconds

  # H9 — Happy path: the Viewed By table puts Priya's opens and reading on one row, and lists her pages
  Scenario: Meera checks how far Priya got through the 12-page LPA
    Given Priya has opened the LPA 3 times
    And Priya has read the LPA for "1=40,2=65,3=70,4=120,5=90,6=250,7=105,8=55,9=45"
    When Meera opens the LPA's reading activity
    Then the request is answered with status 200
    And the reading activity row for "Priya Shah" shows "Sunrise Family Office | LP | 3 | 9 of 12 | 14:00 | 29/11/2026 16:24"
    And the reading activity lists 1 readers, the first read on "29/11/2026 16:24"
    When Meera opens Priya's pages
    Then the pages list shows "Page 6: 4:10 | Page 9: 0:45 | Page 10: not opened | Page 12: not opened"

  # E20 — Edge case: a few seconds still list the reader
  Scenario: A 4-second read is listed as 0:04
    Given Priya has read the LPA for "1=4"
    When Meera opens the LPA's reading activity
    Then the reading activity row for "Priya Shah" shows "1 of 12 | 0:04"

  # E21 — Edge case: the firm's own staff are recorded too, as Staff
  Scenario: Arjun's reading is listed as Staff
    Given Arjun has read the LPA for "1=60,2=60,3=60,4=60,5=120"
    When Meera opens the LPA's reading activity
    Then the reading activity row for "Arjun Mehta" shows "Golden Capital | Staff | 5 of 12 | 6:00"

  # H8, E28 — Edge case: the link reader is listed by email; a deleted link keeps its history
  Scenario: The link reader is listed by email, and as a removed link once deleted
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    And the link reader has read the LPA for "1=600,2=600"
    When Meera opens the LPA's reading activity
    Then the reading activity row for "legal@abc-law.com" shows "— | Emailed link | 2 of 12 | 20:00"
    When the link is deleted
    And Meera opens the LPA's reading activity
    Then the reading activity row for "Removed link" shows "Emailed link | 2 of 12"

  # E23 — Edge case: newest first, 25 to a page
  Scenario: Thirty readers are paged 25 at a time, newest first
    Given 29 other readers have read page 1 of the LPA
    And Priya has read the LPA for "1=30"
    When Meera opens the LPA's reading activity
    Then the reading activity lists 25 readers, the first read on "29/11/2026 16:24"
    When Meera opens the reading activity page 2
    Then the reading activity lists 5 readers, the first read on "28/11/2026 10:04"

  # E24 — Edge case: a file replaced with fewer pages counts only its pages
  Scenario: The LPA was replaced with a 10-page file
    Given Priya has read the LPA for "1=30,2=30,3=30,4=30,5=30,6=30,7=30,8=30,9=30,10=30,11=30,12=30"
    When Arjun reads for "1=30" with a page count of 10
    And Meera opens the LPA's reading activity
    Then the reading activity row for "Priya Shah" shows "10 of 10"

  # E48 — Edge case: someone who opened the document but read nothing in the viewer is still listed
  Scenario: Someone who opened the LPA but read nothing in the viewer is still listed
    Given Arjun has opened the LPA 2 times
    And the LPA was emailed to "legal@abc-law.com" as a view-only link
    And the link reader has opened the LPA 4 times
    When Meera opens the LPA's reading activity
    Then the reading activity row for "Arjun Mehta" shows "Golden Capital | Staff | 2 | — | — | —"
    And the reading activity row for "legal@abc-law.com" shows "Emailed link | 4 | — | —"

  # Empty state
  Scenario: No one has opened the LPA yet
    When Meera opens the LPA's reading activity
    Then the reading activity says "No one has opened this document yet."

  # E13, E14 — Edge case: at most 60 seconds per page per update; exactly 60 is kept
  Scenario: Oversized page times are capped at 60 seconds
    When Priya reads for "6=600,2=60,3=61"
    Then Priya's reading of page 6 totals 60 seconds
    And Priya's reading of page 2 totals 60 seconds
    And Priya's reading of page 3 totals 60 seconds

  # E15 — Edge case: zero, negative and non-numbers are dropped
  Scenario: Zero, negative and text times are ignored
    When Priya reads for "4=0,5=-20,7=abc,8=10"
    Then Priya has no reading of pages "4,5,7"
    And Priya's reading of page 8 totals 10 seconds

  # E16 — Edge case: pages outside the document are dropped, the rest kept
  Scenario: Pages outside the document are ignored
    When Priya reads for "0=10,13=10,2001=10,8=10"
    Then Priya has no reading of pages "0,13,2001"
    And Priya's reading of page 8 totals 10 seconds

  # E17 — Edge case: at most 10 pages per update
  Scenario: Only the first 10 pages of an update count
    When Priya reads for "1=5,2=5,3=5,4=5,5=5,6=5,7=5,8=5,9=5,10=5,11=5"
    Then Priya's reading of page 10 totals 5 seconds
    And Priya has no reading of pages "11"

  # E19 — Edge case: one reader in two browsers has one row per page
  Scenario: Two browsers add to the same row
    When Priya reads for "5=30"
    And Priya reads for "5=30"
    Then Priya's reading of page 5 totals 60 seconds

  # E26 — Edge case: an expired reading token records nothing
  Scenario: A reading token older than 12 hours is ignored
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    When the link reader reads for "1=30" with a token issued 13 hours ago
    Then the request is answered with status 404
    And the LPA has no reading records

  # X4 — Error case: a forged token records nothing
  Scenario: A forged reading token is refused
    When someone sends a reading update with the token "abc"
    Then the request is answered with status 404
    And the LPA has no reading records

  # H13 — Happy path: reading records go with the document
  Scenario: Deleting the LPA deletes its reading records
    Given Priya has read the LPA for "1=40,2=65"
    When the LPA is deleted
    Then the deleted LPA has no reading records or comments

  # H10 — Happy path: an LP is told, naming the firm
  @rack_test
  Scenario: Priya sees the reading notice
    When Priya opens the LPA page
    Then the reading notice says "Your reading activity on this document is visible to Golden Capital."
    And the page has no Viewed By tab

  # H11, E27 — Happy path: a link reader is told, and sends a reading token, even when signed in
  @rack_test
  Scenario: A signed-in user opening the link is the link reader
    Given the LPA was emailed to "legal@abc-law.com" as a view-only link
    When Arjun opens the LPA through the link
    Then the reading notice says "Your reading activity on this document is visible to Golden Capital."
    And the viewer sends reading time with a reading token

  # H12 — Happy path: the firm's own staff are not shown the notice
  @rack_test
  Scenario: Meera sees no reading notice
    When Meera opens the LPA page
    Then there is no reading notice
