@funds
Feature: LP Company Dashboard — previewing as an LP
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

  # H13 — Happy path: the fund team previews Acme as Ravi
  Scenario: Preview as LP
    When the fund team previews "Acme Robotics" as "Ravi Menon" for "Growth Fund I"
    Then I should see "Preview — viewing as Ravi Menon (F-012)."
    And the LP company page should show the widgets "Data Card, Key Kpis, Valuations, Embed Document"

  # E65 — Edge case: previewing Bluefin as Ravi (hidden for him) shows his refusal
  Scenario: Preview for LP without access
    When the fund team previews "Bluefin Health" as "Ravi Menon" for "Growth Fund I"
    Then the LP company page should be refused

  # E66 — Edge case: the fund team's holding page has no Preview or Show Portfolio buttons
  Scenario: Fund team holding page
    When the fund team opens the holding "Acme Robotics" "Series B CCPS" of "Growth Fund I"
    Then I should not see "Show Portfolio"
    And I should not see "Hide Portfolio"
    And I should see "Add Valuation"

  # E67 — Edge case: the retired preview page's Widgets and Track Record tabs are gone, even where records exist
  Scenario: Legacy preview content not shown
    Given the holding "Acme Robotics" "Series B CCPS" of "Growth Fund I" has a legacy widget "Company Overview"
    When the fund team opens the holding "Acme Robotics" "Series B CCPS" of "Growth Fund I"
    Then the holding page should have no Widgets or Track Record tab
    And I should not see "Company Overview"

  # E78 — Edge case: previewing with no usable LP layout says so in the banner
  Scenario: Preview with no usable LP layout
    Given every widget of the LP layout "LP" is disabled
    When the fund team previews "Acme Robotics" as "Ravi Menon" for "Growth Fund I"
    Then I should see "This LP sees only the holdings card. Add widgets to an LP layout"
    And I should see "Open LP layout"

  # E93 — Edge case: the preview banner names the layout and the matched tag
  Scenario: Preview names the layout
    Given the LP layout "LP, FinTech" has widgets:
      | widget    |
      | Data Card |
    Given the company "Paywise Payments" is shown to LPs
    Given LP "Priya Shah" has folio "F-050" in "Growth Fund I"
    Given LP "Priya Shah" has folio "F-051" in "Growth Fund I"
    Given folio "F-051" has allocation entries:
      | formula                  | company          | instrument    | amount |
      | Allocated Portfolio Cost | Paywise Payments | Series A CCPS | 0.30   |
    When the fund team previews "Paywise Payments" as "Priya Shah" for "Growth Fund I"
    Then I should see "Preview — viewing as Priya Shah (F-050, F-051). Layout: \"LP, FinTech\" (company tag Fintech)."

  # X15 — Error case: an LP cannot use preview
  Scenario: LP uses preview
    When LP "Ravi Menon" requests the preview of "Acme Robotics"
    Then the LP company page should be refused

  # X16 — Error case: ?preview=true on Cedar's old holding link no longer opens anything
  Scenario: Preview parameter bypass
    When LP "Ravi Menon" opens the old holding link of "Cedar Logistics" "Series A CCPS" in "Growth Fund I"
    Then the LP company page should say it is not shared
