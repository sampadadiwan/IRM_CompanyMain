# add-jarvis-outbox — the draft's own page in a real browser. Every other Outbox scenario drives requests directly (rack_test), so none
# noticed that on the draft page Approve did nothing (its popup had no host there) and Hold changed nothing on screen (its answer
# updated the list's rows and cards, which the draft page has not got) — owner, 2026-12-18. Business rules E285, E286, E289.
@outbox @ai @javascript
Feature: Acting on a draft from its own page

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera has drafted capital call reminders for Call 4
    And "Meera Iyer" is signed in to the outbox

  # E285 — Approve on the draft page opens the "Approve these reminders" popup for that one draft
  Scenario: E285 Approve opens the popup on the draft page
    When Meera opens the draft of "Arora Holdings"
    And Meera clicks "Approve" on the draft page
    Then the approval popup is open and names "Arora Holdings"

  # E286 — Hold on the draft page shows the held draft at once; Release brings it back
  Scenario: E286 Hold and Release on the draft page
    When Meera opens the draft of "Arora Holdings"
    And Meera clicks "Hold" on the draft page
    Then the draft page shows the status "Held"
    When Meera clicks "Release" on the draft page
    Then the draft page shows the status "Pending"

  # E289 — Discard on the draft page shows the discarded draft at once (owner, 2026-12-18: it looked like a reload; a second click
  # then said "This draft is closed")
  Scenario: E289 Discard on the draft page
    When Meera opens the draft of "Arora Holdings"
    And Meera clicks "Discard" on the draft page
    And Meera confirms the discard in the popup
    Then the draft page shows the status "Discarded"
