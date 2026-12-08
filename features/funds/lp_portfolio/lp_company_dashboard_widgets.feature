@funds
Feature: LP Company Dashboard — which widgets an LP sees
  An LP opens one page per portfolio company — the holdings card for the selected fund, then the widgets of the
  LP layout chosen for the company by its tags. It replaces the per-holding preview page, and the fund team can
  preview it as any LP.
  Worked examples: openspec/changes/lp-folio-portfolio-dashboard/business-rules.md
  (H10–H14, H16, H17, E44, E46, E47, E50, E53–E68, E78, E80–E87, E90, E93, E97, X9–X16, X21)

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    Given the user has role "company_admin"
    Given there is a fund "name=Growth Fund I;currency=INR;show_portfolios=true" for the entity
    Given the fund has the LP allocation formulas
    Given the fund "Growth Fund I" holds:
      | company          | instrument    | purchases | cost_cr | fmv_cr | tags          |
      | Acme Robotics    | Series B CCPS | 1         | 25.00   | 40.00  | Robotics      |
      | Bluefin Health   | Series A CCPS | 1         | 20.00   | 22.00  | HealthTech    |
      | Cedar Logistics  | Series A CCPS | 1         | 15.00   | 18.00  |               |
      | Fenix Mobility   | Seed CCPS     | 1         | 5.00    | 5.00   |               |
      | Fenix Mobility   | Series A CCPS | 1         | 8.00    | 8.00   |               |
      | Paywise Payments | Series A CCPS | 1         | 6.00    | 9.00   | Fintech, NBFC |
    Given LP "Ravi Menon" has folio "F-012" in "Growth Fund I"
    Given folio "F-012" has allocation entries:
      | formula                  | company         | instrument    | amount |
      | Allocated Portfolio Cost | Acme Robotics   | Series B CCPS | 2.50   |
      | Allocated Portfolio FMV  | Acme Robotics   | Series B CCPS | 4.00   |
      | Allocated Portfolio Cost | Cedar Logistics | Series A CCPS | 1.50   |
      | Allocated Portfolio Cost | Bluefin Health  | Series A CCPS | 0.00   |
    Given the fund "Growth Fund I" LP portfolio view is "allocated" with allocation formula "Allocated Portfolio Cost"
    Given the LP layout "LP" has widgets:
      | widget         | size   | metadata               |
      | Data Card      | Medium |                        |
      | Key Kpis       | Medium |                        |
      | Valuations     | XL     |                        |
      | Embed Document | XL     | {name: 'Founder Video'} |
    Given the LP layout "Default" has widgets:
      | widget   |
      | Notes    |
      | Captable |
    Given the company "Acme Robotics" is shown to LPs
    Given the company "Bluefin Health" is shown to LPs
    Given the company "Acme Robotics" has a "video" document named "Founder Video"

  # H11 — Happy path: only the "LP" layout's widgets — no Notes or Captable from Default
  Scenario: Only LP layout widgets render
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP company page should show the widgets "Data Card, Key Kpis, Valuations, Embed Document"
    And the LP company page should not show the widgets "Notes, Captable"

  # E47 — Edge case: a disabled widget never shows
  Scenario: Disabled widget
    Given the LP layout widget "Valuations" in "LP" is disabled
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP company page should not show the widgets "Valuations"

  # E54 — Edge case: no usable LP layout — holdings card plus a message, never the internal widgets
  Scenario: No usable LP layout
    Given every widget of the LP layout "LP" is disabled
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP holdings card should list "Series B CCPS"
    And I should see "No further company information has been shared."
    And the LP company page should not show the widgets "Notes, Captable"

  # E54a — Edge case: no Reports menu, no layout selector, no run buttons for LPs
  Scenario: No internal controls
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the company page should have no internal controls

  # E55 — Edge case: Key KPIs and KPIs show Actual only (Revenue 62.0), never Budget (70.0)
  Scenario: KPIs Actual only
    Given the LP layout "LP" has widgets:
      | widget | size | position |
      | Kpis   | XL   | 5        |
    Given the company "Acme Robotics" has KPIs:
      | as_of      | tag    | kpi     | value |
      | 30/09/2026 | Actual | Revenue | 62.0  |
      | 30/09/2026 | Budget | Revenue | 70.0  |
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the KPIs widget should show "62.00" and not "70.00"

  # E56 — Edge case: only Budget KPIs — "No KPIs reported yet."
  Scenario: Only Budget KPIs
    Given the LP layout "LP" has widgets:
      | widget | size | position |
      | Kpis   | XL   | 5        |
    Given the company "Cedar Logistics" is shown to LPs
    Given the company "Cedar Logistics" has KPIs:
      | as_of      | tag    | kpi     | value |
      | 30/09/2026 | Budget | Revenue | 70.0  |
    When LP "Ravi Menon" opens the company "Cedar Logistics"
    Then I should see "No KPIs reported yet."

  # E57 — Edge case: Portfolio Stats show the selected fund only
  Scenario: Widget data limited to fund
    Given there is a fund "name=Growth Fund II;currency=INR;show_portfolios=true" for the entity
    Given the fund "Growth Fund II" holds:
      | company       | instrument    | purchases | cost_cr | fmv_cr |
      | Acme Robotics | Series C CCPS | 1         | 10.00   | 12.00  |
    Given the LP layout "LP" has widgets:
      | widget          | size | position |
      | Portfolio Stats | XL   | 6        |
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP totals should show FMV "40" Cr for "Growth Fund I"
    And the LP totals should not show FMV "52" Cr for "Growth Fund I"

  # E58 — Edge case: Priya's holdings card shows only the Fenix holding allocated to her
  Scenario: Holdings card hides unallocated holdings
    Given the company "Fenix Mobility" is shown to LPs
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company        | instrument    | amount |
      | Allocated Portfolio Cost | Fenix Mobility | Series A CCPS | 0.40   |
    When LP "Priya Shah" opens the company "Fenix Mobility"
    Then the LP holdings card should list "Series A CCPS"
    And the LP holdings card should not list "Seed CCPS"

  # X13 — Error case: only the chosen layout's widgets render; the internal dashboard is refused
  Scenario: Widget outside the chosen LP layout
    Given the LP layout "LP, FinTech" has widgets:
      | widget          |
      | Portfolio Stats |
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP company page should not show the widgets "Portfolio Stats, Notes"
    When LP "Ravi Menon" requests the internal page of "Acme Robotics"
    Then I should see "Access Denied"

  # E97 — Edge case: without the KPI module the LP page skips KPI widgets, though the layout still holds Key Kpis
  Scenario: KPI widgets skipped without the KPI module
    Given the fund manager does not have the "KPI" module
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP company page should show the widgets "Data Card, Valuations, Embed Document"
    And the LP company page should not show the widgets "Key Kpis"
