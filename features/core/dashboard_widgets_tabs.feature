@core
Feature: Dashboard Widgets page has a tab per dashboard
  Each tab says what its dashboard is and lists its widgets layout by layout. A dashboard with nothing saved shows
  its built-in widgets, so an empty tab says so instead of showing an empty table.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm has these dashboard widgets:
      | dashboard           | layout     | widget         | position | enabled |
      | Fund Dashboard      | Board View | Fund Stats     | 1        | true    |
      | Fund Dashboard      | Default    | Fund Cashflows | 2        | true    |
      | Fund Dashboard      | Default    | Fund Ratios    | 1        | true    |
      | Portfolio Dashboard | Default    | Portfolio IRR  | 1        | false   |

  @rack_test
  Scenario: A tab lists only its dashboard, Default layout first, in position order
    When I open the "Fund Dashboard" widgets tab
    Then the widgets tab "Fund Dashboard" should be open with 3 widgets
    And the widgets page should list "Fund Ratios, Fund Cashflows, Fund Stats" under the layouts "Default, Board View"
    And the widgets page should not mention built-in widgets

  # A disabled widget does not count: the dashboard still shows the built-in ones
  @rack_test
  Scenario Outline: A dashboard with no enabled Default widget says it shows the built-in ones
    When I open the "<dashboard>" widgets tab
    Then the widgets page should say the "<dashboard>" shows its built-in widgets

    Examples:
      | dashboard           |
      | Investor Dashboard  |
      | Portfolio Dashboard |

  @rack_test
  Scenario: A link from before the tabs opens the same dashboard's tab
    When I open the widgets page with the old filter link for "Fund Dashboard"
    Then the widgets tab "Fund Dashboard" should be open with 3 widgets

  @rack_test
  Scenario: All lists every widget, and an unknown tab falls back to it
    When I open the "Nope" widgets tab
    Then the All widgets tab should be open
    And the widgets page should list the widget "Portfolio IRR"
    And the widgets page should list the widget "Fund Stats"

  @rack_test
  Scenario: Filter starts with the open tab's dashboard
    When I open the "Fund Dashboard" widgets tab
    And I open the filter of the widgets page
    Then the widgets tab "Fund Dashboard" should be open with 3 widgets
    And the widgets filter should have the dashboard "Fund Dashboard" chosen

  @rack_test
  Scenario: Clicking a built-in widget opens the new form on it
    When I open the "Investor Dashboard" widgets tab
    Then the first built-in widget of the "Investor Dashboard" should explain itself in a tooltip
    When I click the first built-in widget of the "Investor Dashboard"
    Then the new widget form should have that built-in widget filled in
