@funds
Feature: LP Company Dashboard — the founder video and embedded documents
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

  # H12 — Happy path: the founder video plays inline
  Scenario: Founder video plays
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then a video should play inline

  # E60 — Edge case: Bluefin has no "Founder Video", so no Embed Document widget
  Scenario: Missing named document
    Given the fund "Growth Fund I" LP portfolio view is "whole_fund"
    When LP "Ravi Menon" opens the company "Bluefin Health"
    Then the LP company page should show the widgets "Data Card"
    And a video should not play inline

  # E61 — Edge case: a PDF named "Founder Video" shows in the PDF viewer
  Scenario: PDF embed unchanged
    Given the fund "Growth Fund I" LP portfolio view is "whole_fund"
    Given the company "Bluefin Health" has a "pdf" document named "Founder Video"
    When LP "Ravi Menon" opens the company "Bluefin Health"
    Then the PDF viewer should be shown

  # E62 — Edge case: with two "Founder Video" documents the latest plays
  Scenario: Latest named document
    Given the company "Acme Robotics" has a "video" document named "Founder Video"
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then the video should be the latest "Founder Video" document of "Acme Robotics"

  # E63 — Edge case: the Embed Document widget exposes only the named document
  Scenario: Only the named document exposed
    When LP "Ravi Menon" opens the company "Acme Robotics"
    Then I should not see "Documents"
    And a video should play inline

  # E64 — Edge case: a video in Embed Document plays on the internal fund dashboard too
  Scenario: Video on internal dashboards too
    Given the fund "Growth Fund I" has a "video" document named "Fund Video"
    Given the fund dashboard of "Growth Fund I" has an Embed Document widget named "Fund Video"
    When the fund team opens the fund dashboard of "Growth Fund I"
    Then a video should play inline
