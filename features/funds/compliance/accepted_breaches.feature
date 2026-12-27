@funds
Feature: Accepted breaches
  An approver accepts the names failing today, until a date. A new name, a worse one or the date brings the breach back.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 1)

  Background:
    Given the Horizon compliance setup

  # H1 — Happy path: Kavya is accepted; Arun fails too → open, "New: Arun Mehta", 30 days from the run
  Scenario: H1 New name reopens
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    Then the "Minimum investment per investor" breach came back because "New: Arun Mehta", fix by "2027-01-25"

  # H2 — Happy path: nothing changed, so it stays accepted and nobody is told
  Scenario: H2 Same names stay accepted
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And the nightly compliance run happens on "2026-12-26"
    And the compliance digest is sent on "2026-12-26"
    Then the "Minimum investment per investor" breach is still accepted
    And "Meera" got 0 notices containing "Reopened"

  # H3 — Happy path: the review date arrives → open again, 30 days from that morning
  Scenario: H3 Review date reached
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And the morning compliance job runs on "2027-02-10"
    Then the "Minimum investment per investor" breach came back because "Review date reached", fix by "2027-03-12"

  # H4 — Happy path: two open and one accepted breach → Open counts 2, and the accepted one has its own tab
  @javascript
  Scenario: H4 Accepted leaves the open counts
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And I am signed in to compliance as "Meera"
    When I open Compliance home
    Then the Register pill counts 2
    When I open the register pill "Open"
    Then the register card "Open" reads 2
    When I open the register pill "Explained"
    Then the register card "Explained" reads 1

  # E1 — Edge case: an accepted name gets worse though it is not the worst one
  Scenario: E1 Accepted name worse, not the worst
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And "Chirag Dey" commits only ₹0.40 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Kavya Rao" changes their commitment to ₹0.45 cr
    And the nightly compliance run happens on "2026-12-26"
    Then the "Minimum investment per investor" breach came back because "Worse: Kavya Rao", fix by "2027-01-25"

  # E2 — Edge case: an accepted name gets better, ₹0.50 cr to ₹0.70 cr
  Scenario: E2 Accepted name better
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Kavya Rao" changes their commitment to ₹0.70 cr
    And the nightly compliance run happens on "2026-12-26"
    Then the "Minimum investment per investor" breach is still accepted

  # E3 — Edge case: one of two accepted names is fixed; the other stays accepted
  Scenario: E3 One of two names fixed
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Arun Mehta" changes their commitment to ₹1.00 cr
    And the nightly compliance run happens on "2026-12-26"
    Then the "Minimum investment per investor" breach is still accepted

  # E4 — Edge case: Kavya is fixed the same day Arun starts failing: same count, different name
  Scenario: E4 Name swapped
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Kavya Rao" changes their commitment to ₹1.00 cr
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    Then the "Minimum investment per investor" breach came back because "New: Arun Mehta", fix by "2027-01-25"

  # E5 — Edge case: Acme is accepted at 26.67%; Nila reaches 26.00% and is not the largest
  Scenario: E5 Second company over a single limit
    When the nightly compliance run happens on "2026-11-10"
    And the "Single-investee concentration" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Horizon Growth Fund I" has an investment in "Nila Foods" of ₹70.20 cr on "2026-12-01"
    And the nightly compliance run happens on "2026-12-26"
    Then the "Single-investee concentration" breach came back because "New: Nila Foods", fix by "2027-01-25"

  # E6 — Edge case: accepted with a fix-by of 05/12/2026 → not overdue on 06/12/2026, and nobody is told
  Scenario: E6 Passed fix-by while accepted
    When the nightly compliance run happens on "2026-11-05"
    And the "Single-investee concentration" breach is accepted on "2026-11-12" until "2027-02-10"
    And the morning compliance job runs on "2026-12-06"
    Then on "2026-12-06" the item is not overdue
    And "Meera" got 0 notices containing "Overdue: Single-investee concentration"

  # E7 — Edge case: it was escalated once, then accepted, then came back: late again, it is escalated again
  Scenario: E7 Reopened item can escalate again
    When the nightly compliance run happens on "2026-11-05"
    And the morning compliance job runs on "2026-12-06"
    And the "Single-investee concentration" breach is accepted on "2026-12-07" until "2026-12-20"
    And the morning compliance job runs on "2026-12-20"
    Then the "Single-investee concentration" breach came back because "Review date reached", fix by "2027-01-19"
    When the morning compliance job runs on "2027-01-20"
    Then "Rahul" got 2 notices containing "Overdue: Single-investee concentration"

  # E8 — Edge case: the day before the review date nothing happens
  Scenario: E8 Day before review
    When the nightly compliance run happens on "2026-11-05"
    And the "Single-investee concentration" breach is accepted on "2026-11-12" until "2027-02-10"
    And the morning compliance job runs on "2027-02-09"
    Then the "Single-investee concentration" breach is still accepted

  # E9 — Edge case: the morning job runs twice: one reopening, one digest line
  Scenario: E9 Review job runs twice
    Given Horizon has tagged "Meera" for the compliance digest
    When the nightly compliance run happens on "2026-11-05"
    And the "Single-investee concentration" breach is accepted on "2026-11-12" until "2027-02-10"
    And the morning compliance job runs on "2027-02-10"
    And the morning compliance job runs on "2027-02-10"
    Then the "Single-investee concentration" breach came back because "Review date reached", fix by "2027-03-12"
    When the compliance digest is sent on "2027-02-10"
    Then "Meera" got 1 notice containing "Reopened: Single-investee concentration"

  # E10 — Edge case: accepted before review dates existed: the item says so, and it still reopens when it gets worse
  @javascript
  Scenario: E10 Accepted before this change
    When the nightly compliance run happens on "2026-11-05"
    And the "Single-investee concentration" breach was accepted before review dates existed
    And I am signed in to compliance as "Meera"
    And I open the item "Single-investee concentration"
    Then the compliance page shows "No review date"
    Given "Acme Foods" costs ₹74.25 cr
    When the nightly compliance run happens on "2026-11-06"
    Then the "Single-investee concentration" breach came back because "Worsened since approval", fix by "2026-12-06"

  # E11 — Edge case: 510 accepted but only 500 names kept; 511 fail → "1 more than accepted"
  Scenario: E11 More than 500 failing
    Given 510 more investors commit only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And the nightly compliance run happens on "2026-12-25"
    Then the "Minimum investment per investor" breach is still accepted
    Given 1 more investors commit only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    Then the "Minimum investment per investor" breach came back because "1 more than accepted", fix by "2027-01-25"

  # E12 — Edge case: the check cannot run while accepted: still accepted, and reported as stopped
  Scenario: E12 Can't check while accepted
    When the nightly compliance run happens on "2026-11-05"
    And the "Single-investee concentration" breach is accepted on "2026-11-12" until "2027-02-10"
    Given the estimated expenses of "Horizon Growth Fund I" are blank
    When the nightly compliance run happens on "2026-12-26"
    And the compliance digest is sent on "2026-12-26"
    Then the "Single-investee concentration" breach is still accepted
    And "Meera"'s digest has the line "Stopped: Single-investee concentration" under "Horizon Growth Fund I"

  # E13 — Edge case: tested when a record is made: Acme failed; a later investment passing does not close it
  Scenario: E13 Later record passes
    Given "Horizon Growth Fund I" also carries the fund agreement pack
    And the fund agreement concentration check is tested when a record is made
    When the nightly compliance run happens on "2026-11-05"
    Given the investable funds of "Horizon Growth Fund I" are ₹400.0 cr
    And "Horizon Growth Fund I" has an investment in "Orbit Health" of ₹5.0 cr on "2026-11-06"
    When the nightly compliance run happens on "2026-11-07"
    Then the "fa_concentration" breach is open and has not been accepted

  # E14 — Edge case: tested when a record is made: a later investment fails → "New: Orbit Health"
  Scenario: E14 Later record fails
    Given "Horizon Growth Fund I" also carries the fund agreement pack
    And the fund agreement concentration check is tested when a record is made
    When the nightly compliance run happens on "2026-11-05"
    And the "fa_concentration" breach is accepted on "2026-11-06" until "2027-02-10"
    And "Horizon Growth Fund I" has an investment in "Orbit Health" of ₹5.0 cr on "2026-11-06"
    And the nightly compliance run happens on "2026-11-07"
    Then the "fa_concentration" breach came back because "New: Orbit Health", fix by "2026-12-07"

  # E15 — Edge case: every record that failed is deleted → closed as Record deleted
  Scenario: E15 Failing record deleted
    Given "Horizon Growth Fund I" also carries the fund agreement pack
    And the fund agreement concentration check is tested when a record is made
    When the nightly compliance run happens on "2026-11-05"
    Then the "fa_concentration" item is a breach of "Kite Pay"
    When "Kite Pay" is deleted from the fund
    And the nightly compliance run happens on "2026-11-06"
    Then the "fa_concentration" item is a breach of "Zen Labs"
    When "Zen Labs" is deleted from the fund
    And "Acme Foods" is deleted from the fund
    And the nightly compliance run happens on "2026-11-07"
    Then the "fa_concentration" item on "Horizon Growth Fund I" is closed as "Record deleted"

  # E16 — Edge case: the fund calendar lists only the open items
  Scenario: E16 Calendar
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    Then the fund deadlines of "Horizon Growth Fund I" for "Meera" list only "Continuing interest — pro-rata, Single-investee concentration"

  # X1 — Error case: a review date of today is refused
  @javascript
  Scenario: X1 Review date not after today
    When the nightly compliance run happens on "2026-12-20"
    And I am signed in to compliance as "Meera"
    And I open the item "Single-investee concentration"
    And I ask for an explanation until "0" because "Selling part of it next month"
    Then the compliance page shows "Choose a review date after today"

  # X2 — Error case: a review date 13 months ahead is refused
  @javascript
  Scenario: X2 Review date too far
    When the nightly compliance run happens on "2026-12-20"
    And I am signed in to compliance as "Meera"
    And I open the item "Single-investee concentration"
    And I ask for an explanation until "395" because "Selling part of it next month"
    Then the compliance page shows "Choose a date within 12 months"
