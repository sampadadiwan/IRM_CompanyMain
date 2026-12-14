@startups
Feature: Stakeholder Deals tab
  The stakeholder page's Investment Details menu has a Deals screen listing every deal the stakeholder is in: the deal's name and
  status, the deal investor's Total and Health Score, a step bar (done / skipped / current / open)
  and the current step with its due date, red when overdue. Declined deals are hidden until asked
  for. A user only sees the deals they may open, and the screen only exists when the fund firm has Deals enabled.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And there is an existing investor ""

  # H1 — Happy path: each deal with its status, Total, Health Score, step bar and current step
  Scenario: The Deals tab shows each deal with its step bar and current step
    Given the stakeholder is in these deals:
      | deal          | status      | steps                                                                  | total |
      | Series A Tab  | Interested  | Intro call:done, NDA signed:skipped, Term sheet:current+10, SHA:open  | 1000  |
      | Seed Tab      | Complete    | Intro call:done, SHA:done                                              | 2000  |
    And another stakeholder is in the deal "Someone Else's Deal"
    When I open the Deals tab on the stakeholder page
    Then the Deals tab should show these deals:
      | deal         | status     | total | health score | current step               |
      | Series A Tab | Interested | 1,000 | 25%          | Term sheet, due by         |
      | Seed Tab     | Complete   | 2,000 | 100%         | All steps done.            |
    And the step bar for "Series A Tab" should read "done, skipped, current, open"
    And the step bar for "Seed Tab" should read "done, done"
    # H1 — Health Score uses the grid's colour bands and tooltip
    And the Health Score of "Series A Tab" should be "danger" with the tooltip "1 of 4 steps complete. Pending: NDA signed (skipped), Term sheet, SHA"
    And the Health Score of "Seed Tab" should be "success" with the tooltip "2 of 2 steps complete. All activities complete"
    # E1 — Edge case: another stakeholder's deal is not listed
    And the Deals tab should not show "Someone Else's Deal"

  # E2 — Edge case: an overdue current step is flagged in red with the days overdue
  Scenario: An overdue current step is marked overdue
    Given the stakeholder is in these deals:
      | deal          | status      | steps                                    | total |
      | Bridge Tab    | In Progress | Intro call:done, Term sheet:current-5    | 500   |
    When I open the Deals tab on the stakeholder page
    Then the current step of "Bridge Tab" should be marked overdue by "5 days"
    And the Health Score of "Bridge Tab" should be "warning" with the tooltip "1 of 2 steps complete. Pending: Term sheet"

  # E3 — Edge case: a deal with no steps shows a dash for Health Score and says how to add steps
  Scenario: A deal with no steps set up
    Given the stakeholder is in these deals:
      | deal          | status | steps | total |
      | No Steps Tab  | New    |       | 100   |
    When I open the Deals tab on the stakeholder page
    Then the Deals tab should show these deals:
      | deal         | status | total | health score | current step                    |
      | No Steps Tab | New    | 100   | —            | This deal has no steps set up.  |

  # E4 — Edge case: declined deals are hidden until "Show declined", then listed last
  Scenario: Declined deals are hidden until asked for
    Given the stakeholder is in these deals:
      | deal          | status   | steps                          | total |
      | Live Tab      | Active   | Intro call:current+3, SHA:open | 100   |
      | Declined Tab  | Declined | Intro call:done, SHA:open      | 100   |
    When I open the Deals tab on the stakeholder page
    Then the Deals tab should not show "Declined Tab"
    When I click "Show declined (1)" on the Deals tab
    Then the last deal on the Deals tab should be "Declined Tab"
    When I click "Hide declined" on the Deals tab
    Then the Deals tab should not show "Declined Tab"

  # E5 — Edge case: a stakeholder in no deals gets an empty state
  Scenario: A stakeholder in no deals
    When I open the Deals tab on the stakeholder page
    Then the Deals tab should say "This stakeholder is not in any deal yet."

  # H2 — Happy path: the deal name opens the deal
  Scenario: Clicking the deal name opens the deal
    Given the stakeholder is in these deals:
      | deal          | status | steps            | total |
      | Open Me Tab   | Active | Intro call:current+3 | 100   |
    When I open the Deals tab on the stakeholder page
    And I click the deal name "Open Me Tab" on the Deals tab
    Then I should be on the deal page for "Open Me Tab"

  # X1 — Excluded: an employee sees only the deals they have access to
  Scenario: An employee sees only the deals they may open
    Given the stakeholder is in these deals:
      | deal           | status | steps                | total |
      | Allowed Tab    | Active | Intro call:current+3 | 100   |
      | Forbidden Tab  | Active | Intro call:current+3 | 100   |
    And the user is no longer a company admin
    And I am given read access to the stakeholder
    And I am given employee access to the deal "Allowed Tab"
    When I open the Deals tab on the stakeholder page
    Then the Deals tab should show these deals:
      | deal        | status | total | health score | current step     |
      | Allowed Tab | Active | 100   | 0%           | Intro call       |
    And the Deals tab should not show "Forbidden Tab"

  # X2 — Excluded: no Deals screen when the fund firm has Deals turned off
  Scenario: No Deals tab without the Deals permission
    Given my firm has deals turned off
    Then I should not see the Deals tab
