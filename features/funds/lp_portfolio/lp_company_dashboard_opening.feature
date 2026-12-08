@funds
Feature: LP Company Dashboard — opening a company and holding links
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

  # H10 — Happy path: Ravi opens Acme from his portfolio; the holdings card shows his own share under own share
  Scenario: LP opens a shared company
    Given the fund "Growth Fund I" LP portfolio view is "allocated_with_share" with allocation formula "Allocated Portfolio Cost" and FMV formula "Allocated Portfolio FMV"
    When LP "Ravi Menon" opens the portfolio of "Growth Fund I"
    And I click "Acme Robotics"
    Then the LP company page should be open for "Acme Robotics"
    And the LP holdings card should list "Series B CCPS"
    And the LP holdings card should show Your cost "₹2.50 Cr" and Your FMV "₹4.00 Cr"

  # H16 — Happy path: an old holding link lands on the company's LP page
  Scenario: Old holding link redirects
    When LP "Ravi Menon" opens the old holding link of "Acme Robotics" "Series B CCPS" in "Growth Fund I"
    Then the LP company page should be open for "Acme Robotics"

  # H17 — Happy path: after the carry-over Ravi can open Cedar, whose holding had Show Portfolio on
  Scenario: Carry-over at release
    Given the holding "Cedar Logistics" "Series A CCPS" of "Growth Fund I" had Show Portfolio "on"
    When the carry-over runs
    And LP "Ravi Menon" opens the company "Cedar Logistics"
    Then the LP company page should be open for "Cedar Logistics"

  # E44 — Edge case: in Ravi's list Acme (shared) is a link, Cedar (not shared) is plain text
  Scenario: Company link only when openable
    When LP "Ravi Menon" opens the portfolio of "Growth Fund I"
    Then the LP portfolio should link "Acme Robotics" and not "Cedar Logistics"

  # E44 — Edge case: the purchases list follows the same rule (it used to link the fund team's investor and
  # instrument pages, which refused the LP); the instrument is plain text and Acme opens its LP page
  Scenario: Purchases list links only to pages the LP can open
    When LP "Ravi Menon" opens the purchases list of "Growth Fund I"
    Then the LP portfolio should link "Acme Robotics" and not "Cedar Logistics"
    And the LP purchases list should not link the instrument "Series B CCPS"
    When the LP clicks the company link "Acme Robotics"
    Then the LP company page should be open for "Acme Robotics"

  # E46 — Edge case: the company switch alone grants nothing when the fund is Hidden
  Scenario: Switch alone grants nothing
    Given the fund "Growth Fund I" LP portfolio view is "hidden"
    When LP "Ravi Menon" opens the company "Acme Robotics" for "Growth Fund I"
    Then the LP company page should be refused

  # E50 — Edge case: a company carried over in a Hidden fund stays invisible
  Scenario: Carried over in a hidden fund
    Given there is a fund "name=Growth Fund II;currency=INR;show_portfolios=false" for the entity
    Given the fund "Growth Fund II" holds:
      | company       | instrument    | purchases | cost_cr | fmv_cr |
      | Acme Robotics | Series C CCPS | 1         | 10.00   | 12.00  |
    Given LP "Anita Rao" has folio "G-007" in "Growth Fund II"
    Given the holding "Acme Robotics" "Series C CCPS" of "Growth Fund II" had Show Portfolio "on"
    When the carry-over runs
    And LP "Anita Rao" opens the company "Acme Robotics" for "Growth Fund II"
    Then the LP company page should be refused

  # E53 — Edge case: Cedar is visible to Ravi but not shared
  Scenario: Switched-off company address
    When LP "Ravi Menon" opens the company "Cedar Logistics"
    Then the LP company page should say it is not shared

  # E68 — Edge case: an old link to a holding hidden from Ravi is refused
  Scenario: Old link to a hidden holding
    When LP "Ravi Menon" opens the old holding link of "Bluefin Health" "Series A CCPS" in "Growth Fund I"
    Then the LP company page should be refused

  # E80 — Edge case: the holding page points to the company
  Scenario: Holding page points to the company
    When the fund team opens the holding "Acme Robotics" "Series B CCPS" of "Growth Fund I"
    Then I should see "Sharing with LPs has moved to the company: use Show to LPs on the company page and the LP layouts in dashboard settings."
