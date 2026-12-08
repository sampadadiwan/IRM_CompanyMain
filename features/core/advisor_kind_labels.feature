@fund_advisor_staff @core
Feature: Fund Advisor vs Investor Advisor on screen
  One advisor record holds both kinds; the screens say which one each is. A record with a staff role
  (employee, approver, company admin) is a Fund Advisor, investor-only is an Investor Advisor, and a
  record with both is shown as "Fund Advisor + Investor" and warned about in the Health Check.
  The persona dropdown is deliberately unchanged.

  Background:
    Given the Fund Advisor staff cast exists

  # K1 — the Advisors list labels each record by kind, and the add button says Fund Advisor
  Scenario: K1 The Advisors list shows each advisor's kind
    Given "Rita" also acts as an investor at "Acme Ventures"
    When "Priya" opens the Advisors list
    Then the Advisors list shows "Frank Stevens" as "Fund Advisor"
    And the Advisors list shows "Dana Park" as "Investor Advisor"
    And the Advisors list shows "Rita Cole" as "Investor Advisor"
    And the Advisors page offers "New Fund Advisor"

  # K2 — a record with both a staff role and the investor role is shown as mixed and warned about
  Scenario: K2 A mixed-role record is flagged
    Given "Bob" also acts as an investor at "Acme Ventures"
    When "Priya" opens the Advisors list
    Then the Advisors list shows "Bob Lee" as "Fund Advisor + Investor"
    And Bob's Acme grant has the health check warning "This grant mixes Fund Advisor and Investor Advisor roles"

  # K3 — the edit form is titled by kind
  Scenario: K3 The advisor form is titled by kind
    When "Priya" opens the edit form for "Frank"'s Acme grant
    Then the form title starts with "Fund Advisor : frank.stevens@fas.test"
    When "Priya" opens the edit form for "Dana"'s Acme grant
    Then the form title starts with "Investor Advisor : dana.park@fas.test"
