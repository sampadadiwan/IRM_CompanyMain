@funds
Feature: Notifications, digest and export
  Internal notices only — the digest goes out only when something changed; exports respect fund access.
  Worked examples: openspec/changes/archive/2026-11-06-fund-compliance-monitoring/business-rules.md (group 6)

  Background:
    Given the Horizon compliance setup

  # H29 — Happy path: the first digest says "3 new breaches, 1 needs review, 1 duty due in 7 days"
  Scenario: H29 First digest
    Given "Horizon Growth Fund I" also carries the fund agreement pack
    And a needs-review result is stored for "Horizon Growth Fund I" on "2027-01-08"
    And a duty of "Horizon Growth Fund I" is due on "2027-01-15"
    When the nightly compliance run happens on "2027-01-08"
    And the compliance digest is sent on "2027-01-08"
    Then "Meera" got a digest saying "3 new breaches, 1 needs review, 1 duty due in 7 days"

  # H30 — Happy path: assigning an item tells the assignee by email and in-app
  Scenario: H30 Assignment email
    When the nightly compliance run happens on "2026-11-05"
    And "Meera" assigns the "Single-investee concentration" item to "Arjun"
    Then "Arjun" got the compliance notice "Single-investee concentration on Horizon Growth Fund I assigned to you"
    And an email went to "Arjun" about "assigned to you"

  # H31 — Happy path: Meera exports Q2 FY27 for Growth Fund I with results, items and duties
  Scenario: H31 Quarter export
    When the nightly compliance run happens on "2026-09-30"
    And "Meera" exports the register from "2026-07-01" to "2026-09-30"
    Then the export has results for "Horizon Growth Fund I"
    And the export has register items for "Horizon Growth Fund I"

  # E45 — Edge case: a quiet day sends no email
  Scenario: E45 Quiet day
    When the nightly compliance run happens on "2026-11-05"
    And the compliance digest is sent on "2026-11-05"
    And the nightly compliance run happens on "2026-11-06"
    And the compliance digest is sent on "2026-11-06"
    Then "Meera" got 1 compliance digest

  # E46 — Edge case: an explanation asks the approvers (Rahul) by email and in-app
  Scenario: E46 Approval request
    When the nightly compliance run happens on "2026-11-05"
    And "Meera" explains the "Single-investee concentration" item with "Exit of Acme agreed for Q4"
    Then "Rahul" got the compliance notice "Explanation request from Meera Test needs approval"
    And an email went to "Rahul" about "needs approval"

  # E47 — Edge case: Vikram cannot see GIFT Opportunities, so his export has no GIFT rows
  Scenario: E47 Export respects access
    Given "Horizon GIFT Opportunities" also carries the fund agreement pack
    When the nightly compliance run happens on "2026-11-05" for "Horizon GIFT Opportunities"
    And "Vikram" exports the register from "2026-11-01" to "2026-11-30"
    Then the export has no rows for "Horizon GIFT Opportunities"

  # H10 — Happy path: a check that worked yesterday cannot run today → one line, with a link (openspec/changes/compliance-trust-and-daily-use/business-rules.md, group 3, from here down)
  Scenario: H10 Stopped check in the digest
    When the nightly compliance run happens on "2026-12-25"
    And the compliance digest is sent on "2026-12-25"
    Given the estimated expenses of "Horizon Growth Fund I" are blank
    When the nightly compliance run happens on "2026-12-26"
    And the compliance digest is sent on "2026-12-26"
    Then "Meera"'s digest has the line "Stopped: Single-investee concentration" under "Horizon Growth Fund I"
    And the email to "Meera" links that line to its record

  # H11 — Happy path: changes in two funds → two headings, and each line opens its record
  Scenario: H11 Lines link and group by fund
    Given "Horizon GIFT Opportunities" also carries the fund agreement pack
    And the fund agreement concentration on "Horizon GIFT Opportunities" has an open item
    When the nightly compliance run happens on "2026-11-05"
    And the compliance digest is sent on "2026-11-05"
    Then the email to "Meera" has the headings "Horizon GIFT Opportunities, Horizon Growth Fund I"
    And "Meera"'s digest has the line "New breach: Single-investee concentration" under "Horizon Growth Fund I"
    And the email to "Meera" links that line to its record

  # H12 — Happy path: an accepted breach came back → the digest names who is new
  Scenario: H12 Reopened in the digest
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    And the compliance digest is sent on "2026-12-26"
    Then "Meera"'s digest has the line "Reopened: Minimum investment per investor — Arun Mehta is new. Fix by 25/01/2027" under "Horizon Growth Fund I"

  # E24 — Edge case: still stopped the next day → not said again
  Scenario: E24 Still stopped next day
    Given the estimated expenses of "Horizon Growth Fund I" are blank
    When the nightly compliance run happens on "2026-12-25"
    And the compliance digest is sent on "2026-12-25"
    And the nightly compliance run happens on "2026-12-26"
    And the compliance digest is sent on "2026-12-26"
    Then "Meera" got 1 notice containing "Stopped: Single-investee concentration"

  # E25 — Edge case: a check that never worked is said once, as stopped
  Scenario: E25 Never worked
    Given the estimated expenses of "Horizon Growth Fund I" are blank
    When the nightly compliance run happens on "2026-12-25"
    And the compliance digest is sent on "2026-12-25"
    Then "Meera"'s digest has the line "Stopped: Single-investee concentration — estimated expenses is missing" under "Horizon Growth Fund I"

  # E26 — Edge case: a digest queued before links existed still sends
  Scenario: E26 Old notice in the queue
    When a digest with plain-text lines from before links is emailed to "Meera"
    Then the email to "Meera" shows "New breach: Acme" without a link

  # X10 — Error case: Vikram gets the digest but cannot see GIFT Opportunities
  Scenario: X10 Recipient can't see a fund
    Given "Horizon GIFT Opportunities" also carries the fund agreement pack
    And "Vikram" also gets the digest but sees only "Horizon Growth Fund I" and "Horizon Seed Fund"
    And the fund agreement concentration on "Horizon GIFT Opportunities" has an open item
    When the nightly compliance run happens on "2026-11-05"
    And the compliance digest is sent on "2026-11-05"
    Then "Vikram"'s digest has the line "New breach: Single-investee concentration" under "Horizon Growth Fund I"
    And "Vikram"'s digest has no line about "GIFT"

  # E27 — Edge case: 22.00% yesterday, 24.07% today → close to its limit, said once
  Scenario: E27 Becomes close to limit
    Given "Acme Foods" costs ₹59.4 cr
    When the nightly compliance run happens on "2026-12-24"
    And the compliance digest is sent on "2026-12-24"
    And "Acme Foods" costs ₹65.0 cr
    And the nightly compliance run happens on "2026-12-25"
    And the compliance digest is sent on "2026-12-25"
    Then "Meera"'s digest has the line "Close to limit: Single-investee concentration — ₹2.50 cr left" under "Horizon Growth Fund I"
    When the nightly compliance run happens on "2026-12-26"
    And the compliance digest is sent on "2026-12-26"
    Then "Meera" got 1 notice containing "Close to limit: Single-investee concentration"
