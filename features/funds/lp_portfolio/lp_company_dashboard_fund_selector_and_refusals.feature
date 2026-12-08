@funds
Feature: LP Company Dashboard — the fund selector and refusals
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

  # H14 — Happy path: Anita holds Acme through two funds; the selector defaults to Growth Fund I and switches to II
  Scenario: Fund selector
    Given there is a fund "name=Growth Fund II;currency=INR;show_portfolios=true" for the entity
    Given the fund "Growth Fund II" holds:
      | company       | instrument    | purchases | cost_cr | fmv_cr |
      | Acme Robotics | Series C CCPS | 1         | 10.00   | 12.00  |
    Given the fund "Growth Fund II" has the formula "Allocated Cost II" of type "AllocatePortfolioInvestment"
    Given the fund "Growth Fund II" LP portfolio view is "allocated" with allocation formula "Allocated Cost II"
    Given LP "Anita Rao" has folio "F-031" in "Growth Fund I"
    Given LP "Anita Rao" has folio "G-007" in "Growth Fund II"
    Given folio "F-031" has allocation entries:
      | formula                  | company       | instrument    | amount |
      | Allocated Portfolio Cost | Acme Robotics | Series B CCPS | 1.25   |
    Given folio "G-007" has allocation entries:
      | formula           | company       | instrument    | amount |
      | Allocated Cost II | Acme Robotics | Series C CCPS | 0.50   |
    When LP "Anita Rao" opens the company "Acme Robotics"
    Then the LP holdings card should list "Series B CCPS"
    When the LP switches the fund selector to "Growth Fund II"
    Then the LP holdings card should list "Series C CCPS"
    And the LP holdings card should not list "Series B CCPS"

  # E59 — Edge case: a Hidden second fund is not offered in the selector
  Scenario: Only qualifying funds in selector
    Given there is a fund "name=Growth Fund II;currency=INR;show_portfolios=false" for the entity
    Given the fund "Growth Fund II" holds:
      | company       | instrument    | purchases | cost_cr | fmv_cr |
      | Acme Robotics | Series C CCPS | 1         | 10.00   | 12.00  |
    Given LP "Ravi Menon" has folio "F-013" in "Growth Fund II"
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then I should not see "Growth Fund II"
    And the LP holdings card should list "Series B CCPS"

  # X9 — Error case: Bluefin is outside Ravi's visible set
  Scenario: Company outside visible set
    When LP "Ravi Menon" opens the company "Bluefin Health"
    Then the LP company page should be refused

  # X10 — Error case: an LP of another fund manager is refused
  Scenario: Other fund manager's LP
    Given there is an LP "Lena Fischer" of another fund manager
    When LP "Lena Fischer" opens the company "Acme Robotics"
    Then the LP company page should be refused

  # X11 — Error case: a fund the LP cannot access is refused
  Scenario: Fund not accessible
    Given there is a fund "name=Growth Fund II;currency=INR;show_portfolios=true" for the entity
    When LP "Ravi Menon" opens the company "Acme Robotics" for "Growth Fund II"
    Then the LP company page should be refused

  # X12 — Error case: a Hidden fund's company page is refused
  Scenario: Hidden fund page
    Given the fund "Growth Fund I" LP portfolio view is "hidden"
    When LP "Ravi Menon" opens the company "Acme Robotics" for "Growth Fund I"
    Then the LP company page should be refused

  # X14 — Error case: the company's internal pages stay closed to LPs
  Scenario: Internal addresses stay closed
    When LP "Ravi Menon" requests the internal page of "Acme Robotics"
    Then I should see "Access Denied"

  # X21 — Error case: without the fund portfolios module the LP company page is refused
  Scenario: LP page refused without the module
    Given the fund manager does not have the "fund portfolios" module
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the LP company page should be refused
