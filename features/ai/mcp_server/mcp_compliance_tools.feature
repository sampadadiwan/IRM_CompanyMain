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

  # Acme ₹72.00 cr and Zen Labs ₹20.00 cr of ₹270.00 cr: 25% is ₹67.50 cr. ₹50 cr more takes Zen Labs to 25.93%
  Scenario: Room for one company, and a purchase to try
    Given the compliance day is "2026-12-26"
    When "Meera" asks check_company_room about "Horizon Growth Fund I" with '{}'
    Then the lookup's answer has:
      | where                                      | what                 |
      | limits.0.limit                             | 25%, regulation      |
      | limits.0.measured_against                  | ₹270.00 cr           |
      | companies.0.company                        | Acme Foods           |
      | companies.0.each_limit.0.room              | ₹4.50 cr over        |
      | a_company_not_held_yet.0.room              | ₹67.50 cr left       |
    And no compliance result was stored for the answer
    When "Meera" asks check_company_room about "Horizon Growth Fund I" with '{"company": "zen", "extra_amount": 500000000}'
    Then the lookup's answer has:
      | where                                               | what           |
      | companies.0.each_limit.0.room                       | ₹47.50 cr left |
      | companies.0.each_limit.0.after_the_purchase.share   | 25.93%         |
      | companies.0.each_limit.0.after_the_purchase.inside  | false          |
    And the lookup's answer does not have "Acme Foods"

  # Kite Pay's ₹14.00 cr note became shares: the rule counts ₹28.00 cr, the fund still holds ₹14.00 cr
  Scenario: A note that became shares is counted twice, and the answer says so
    Given the "Kite Pay" purchase was a note that became shares counted at the same cost
    And the compliance day is "2026-12-26"
    When "Meera" asks check_company_room about "Horizon Growth Fund I" with '{"company": "Kite"}'
    Then the lookup's answer has:
      | where                              | what                                  |
      | companies.0.counted_by_the_limit   | ₹28.00 cr                             |
      | companies.0.still_held_at_cost     | ₹14.00 cr                             |
      | companies.0.why_they_differ        | counts both the first purchase and the shares |

  Scenario: Room can't be worked out, or the question is wrong
    Given the estimated expenses of "Horizon Growth Fund I" are blank
    When "Meera" asks check_company_room about "Horizon Growth Fund I" with '{}'
    Then the lookup's answer has:
      | where                         | what               |
      | could_not_work_out.0.missing  | estimated expenses |
    When "Meera" asks check_company_room about "Horizon Seed Fund" with '{}'
    Then the lookup answers "No rules are attached"
    When "Meera" asks check_company_room about "Horizon Growth Fund I" with '{"extra_amount": -5}'
    Then the lookup answers "more than 0"

  # Zen Labs rises past Acme between the runs
  Scenario: What changed between two runs
    Given the nightly compliance run happens on "2026-11-10"
    And "Kavya Rao" commits only ₹0.50 cr to "Horizon Growth Fund I"
    And the nightly compliance run happens on "2026-12-26"
    And the compliance day is "2026-12-27"
    When "Meera" asks compare_compliance_results about "Horizon Growth Fund I" with '{"from_date": "2026-11-01"}'
    Then the lookup's answer has:
      | where                      | what                           |
      | compared_from              | 2026-11-10                     |
      | compared_to                | 2026-12-26                     |
      | note                       | first run ever                 |
      | changed                    | Minimum investment per investor |
      | changed                    | result was pass, now breach    |
      | changed                    | Kavya Rao                      |
      | breaches_opened            | Minimum investment per investor |
      | runs.days_since_latest     | 1                              |
    When "Meera" asks compare_compliance_results about "Horizon Growth Fund I" with '{"from_date": "2026-01-01", "to_date": "2026-02-01"}'
    Then the lookup answers "after these dates"
    When "Meera" asks compare_compliance_results about "Horizon Seed Fund" with '{}'
    Then the lookup answers "No run has finished"

  Scenario: The rules, and what was entered in Setup
    When "Meera" uses the lookup list_compliance_rules with '{}'
    Then the lookup's answer has:
      | where                     | what                  |
      | rule_sets.0.funds         | Horizon Growth Fund I |
      | rule_sets.0.kind_of_rule  | regulation            |
      | rule_sets.0.checks        | at most 25%           |
      | not_monitored             | Horizon Seed Fund     |
    And the lookup's answer does not have "Category III"
    When "Meera" uses the lookup get_compliance_setup with '{}'
    Then the lookup's answer has:
      | where             | what      |
      | compliance_owner  | Meera     |
      | inputs            | ₹30.00 cr |
      | inputs            | Sponsor   |

  Scenario: One check with its working, though it passed
    Given the nightly compliance run happens on "2026-12-26"
    When "Meera" uses the lookup list_compliance_limits with '{"check_key": "sebi_ci_prorata_cat12"}'
    Then the lookup gives 1 row
    And every row of the lookup has "how_it_was_checked"
    When "Meera" uses the lookup list_compliance_limits with '{"check_key": "sector_limit"}'
    Then the lookup is refused, naming "sebi_ci_prorata_cat12"

  # The five gold questions (G606–G610) have records that answer them, and building them twice changes nothing
  Scenario: Gold questions have their records
    Given the gold compliance records are built twice
    Then the lookups hold the answers to gold questions G606 to G610
