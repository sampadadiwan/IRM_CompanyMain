@funds
Feature: LP Company Dashboard — choosing the LP layout by tag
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

  # E81 — Edge case: a FinTech company gets "LP, FinTech" instead of "LP"
  Scenario: Tag-specific layout replaces LP
    Given the LP layout "LP, FinTech" has widgets:
      | widget    |
      | Data Card |
      | Kpis      |
    Given the company "Paywise Payments" is shown to LPs
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company          | instrument    | amount |
      | Allocated Portfolio Cost | Paywise Payments | Series A CCPS | 0.30   |
    When LP "Priya Shah" opens the company "Paywise Payments"
    Then the LP company page should show the widgets "Data Card, Kpis"
    And the LP company page should not show the widgets "Valuations, Embed Document"

  # E82 — Edge case: layout tags match ignoring case and spaces
  Scenario: Case and spaces ignored
    Given the LP layout "lp ,  fintech" has widgets:
      | widget |
      | Kpis   |
    Given the company "Paywise Payments" is shown to LPs
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company          | instrument    | amount |
      | Allocated Portfolio Cost | Paywise Payments | Series A CCPS | 0.30   |
    When LP "Priya Shah" opens the company "Paywise Payments"
    Then the LP company page should show the widgets "Kpis"
    And the LP company page should not show the widgets "Valuations"

  # E83 — Edge case: the layout matching the most company tags wins
  Scenario: Most matching tags wins
    Given the LP layout "LP, FinTech" has widgets:
      | widget |
      | Kpis   |
    Given the LP layout "LP, FinTech, NBFC" has widgets:
      | widget          |
      | Portfolio Stats |
    Given the company "Paywise Payments" is shown to LPs
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company          | instrument    | amount |
      | Allocated Portfolio Cost | Paywise Payments | Series A CCPS | 0.30   |
    When LP "Priya Shah" opens the company "Paywise Payments"
    Then the LP company page should show the widgets "Portfolio Stats"
    And the LP company page should not show the widgets "Kpis"

  # E84 — Edge case: a tie goes to the layout name that comes first
  Scenario: Tie goes to the first name
    Given the LP layout "LP, Fintech" has widgets:
      | widget |
      | Kpis   |
    Given the LP layout "LP, NBFC" has widgets:
      | widget          |
      | Portfolio Stats |
    Given the company "Paywise Payments" is shown to LPs
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company          | instrument    | amount |
      | Allocated Portfolio Cost | Paywise Payments | Series A CCPS | 0.30   |
    When LP "Priya Shah" opens the company "Paywise Payments"
    Then the LP company page should show the widgets "Kpis"
    And the LP company page should not show the widgets "Portfolio Stats"

  # E85 — Edge case: a matching layout with every widget disabled is skipped for "LP"
  Scenario: Empty matching layout skipped
    Given the LP layout "LP, FinTech" has widgets:
      | widget | enabled |
      | Kpis   | no      |
    Given the company "Paywise Payments" is shown to LPs
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company          | instrument    | amount |
      | Allocated Portfolio Cost | Paywise Payments | Series A CCPS | 0.30   |
    When LP "Priya Shah" opens the company "Paywise Payments"
    Then the LP company page should show the widgets "Data Card, Valuations"

  # E86 — Edge case: a widget tagged NBFC inside "LP" shows only for NBFC companies
  Scenario: Widget tag narrows within LP
    Given the LP layout "LP" has widgets:
      | widget | size | position | tags |
      | Kpis   | XL   | 7        | NBFC |
    Given the company "Paywise Payments" is shown to LPs
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company          | instrument    | amount |
      | Allocated Portfolio Cost | Paywise Payments | Series A CCPS | 0.30   |
      | Allocated Portfolio Cost | Acme Robotics    | Series B CCPS | 0.50   |
    When LP "Priya Shah" opens the company "Paywise Payments"
    Then the LP company page should show the widgets "Kpis, Data Card"
    When LP "Priya Shah" opens the company "Acme Robotics"
    Then the LP company page should not show the widgets "Kpis"
    And the LP company page should show the widgets "Data Card"

  # E87 — Edge case: the viewing LP's own tags never unlock a widget
  Scenario: Viewer's tags ignored
    Given the LP layout "LP" has widgets:
      | widget | size | position | tags |
      | Kpis   | XL   | 7        | NBFC |
    Given the LP user of "Ravi Menon" is tagged "NBFC"
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP company page should not show the widgets "Kpis"

  # E90 — Edge case: "LPX" and "Help" are internal layouts, never used for LPs
  Scenario: Only the exact LP tag
    Given the LP layout "LPX" has widgets:
      | widget |
      | Notes  |
    Given the LP layout "Help" has widgets:
      | widget |
      | Notes  |
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP company page should not show the widgets "Notes"
    And the LP company page should show the widgets "Data Card"
