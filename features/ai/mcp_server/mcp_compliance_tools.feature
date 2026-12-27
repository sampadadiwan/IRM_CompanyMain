@ai @funds
Feature: Assistants answer compliance questions
  Five read-only lookups give the assistants the same rows as the compliance screens, with the day of the run.
  Worked examples: openspec/changes/compliance-trust-and-daily-use/business-rules.md (group 8)

  Background:
    Given the Horizon compliance setup

  # H23 — Happy path: two open breaches and one accepted: "open" gives the two
  Scenario: H23 What is open
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    And the "Minimum investment per investor" breach is accepted on "2026-12-27" until "2027-03-27"
    When "Meera" uses the lookup list_compliance_items with '{"state": "open"}'
    Then the lookup's checks are "Continuing interest — pro-rata, Single-investee concentration"
    And every row of the lookup has "fix_by, view_link, result_of"
    When "Meera" uses the lookup list_compliance_items with '{"state": "explained"}'
    Then the lookup's checks are "Minimum investment per investor"
    And every row of the lookup has "accepted_until, view_link"

  # H24 — Happy path: Kavya was accepted; Arun is new, short by ₹0.40 cr
  Scenario: H24 Who is failing
    Given "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-11-10"
    And the "Minimum investment per investor" breach is accepted on "2026-11-12" until "2027-02-10"
    And "Arun Mehta" commits only ₹0.60 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    When "Meera" uses the lookup get_compliance_item for "Minimum investment per investor"
    Then the lookup says who fails: "Arun Mehta, ₹0.40 cr, new; Kavya Rao, ₹0.50 cr, accepted"

  # H25 — Happy path: ₹65.00 cr ÷ ₹270.00 cr = 24.07% of 25%
  Scenario: H25 Close to a limit
    Given "Acme Foods" costs ₹65.0 cr
    And the nightly compliance run happens on "2026-12-26"
    When "Meera" uses the lookup list_compliance_limits with '{"close_to_limit": true}'
    Then the lookup's checks are "Single-investee concentration"
    And the lookup's first row has room_left "₹2.50 cr left"
    And the lookup's first row has fund "Horizon Growth Fund I"

  # H26 — Happy path: the same duties and requests as the Duties and Approvals pages
  Scenario: H26 Duties and requests
    Given the nightly compliance run happens on "2026-11-05"
    And "Meera" has 1 more duties due on "2026-11-06"
    And the compliance day is "2026-11-05"
    And "Meera" asked to detach the SEBI pack from "Horizon Growth Fund I"
    And "Arjun" has a pending override of "Single-investee concentration" on "Horizon Growth Fund I" at 20
    When "Rahul" uses the lookup list_compliance_duties with '{"state": "due"}'
    Then the lookup gives 1 row
    And every row of the lookup has "duty, due_on, owner, view_link"
    When "Rahul" uses the lookup list_compliance_requests with '{"state": "waiting", "for_me": true}'
    Then the lookup gives 2 rows
    And every row of the lookup has "what, change, asked_by, can_be_decided_by, view_link"
    When "Meera" uses the lookup list_compliance_requests with '{"for_me": true}'
    Then the lookup gives 1 row

  # E51 — Edge case: no pack on the Seed Fund: not monitored, and the answer never says compliant
  Scenario: E51 Nothing monitored
    Given the nightly compliance run happens on "2026-12-26"
    When "Meera" uses the lookup list_compliance_limits for the fund "Horizon Seed Fund"
    Then the lookup gives 0 rows
    And the lookup says "Horizon Seed Fund" is not monitored
    And the lookup reminds that it does not show a fund is compliant

  # E52 — Edge case: the last run was three days ago
  Scenario: E52 Old results
    Given the nightly compliance run happens on "2026-12-26"
    And the compliance day is "2026-12-29"
    When "Meera" uses the lookup list_compliance_limits for the fund "Horizon Growth Fund I"
    Then every row of the lookup is of "2026-12-26" and out of date
    When "Meera" uses the lookup list_compliance_items with '{"state": "open"}'
    Then every row of the lookup is of "2026-12-26" and out of date

  # X17 — Error case: a filter that doesn't exist is refused, naming the ones that do
  Scenario Outline: X17 Unknown filter
    Given the nightly compliance run happens on "2026-12-26"
    When "Meera" uses the lookup <lookup> with '<arguments>'
    Then the lookup is refused, naming "<allowed>"

    Examples:
      | lookup                   | arguments                                  | allowed   |
      | list_compliance_items    | {"query": {"severity_eq": "breach"}}       | status    |
      | list_compliance_items    | {"state": "late"}                          | overdue   |
      | list_compliance_limits   | {"state": "compliant"}                     | pass      |
      | list_compliance_duties   | {"query": {"severity_eq": "breach"}}       | due_on    |
      | list_compliance_requests | {"query": {"reason_cont": "x"}}            | kind      |

  # The five gold questions (G606–G610) have records that answer them, and building them twice changes nothing
  Scenario: Gold questions have their records
    Given the gold compliance records are built twice
    Then the lookups hold the answers to gold questions G606 to G610
