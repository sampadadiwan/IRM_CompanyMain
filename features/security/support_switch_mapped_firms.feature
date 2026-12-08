@core @security
Feature: Support switches in single policy methods reach only firms support may act in
  Some policy methods had their own `|| support?` switch, outside the shared employee rule: firm settings,
  access rights, folders, documents, KYC, AML reports, tasks, email bounce events. `support?` is true for
  any CapHive support user and for a whole Login-as session, so those methods let support act in ANY
  firm. Now (ApplicationPolicy#support_for?): in the user's own firm as before; in another firm only
  CapHive support on its own role with a live mapping to it; a Login-as session never outside the
  acted-as user's firm. Decided 2026-12-08: firm settings need a mapping even for a firm support created.
  People: Anita (CapHive support) is mapped to Kiran's own firm "Kiran Family Trust" only; Kiran is an
  LP of "Sahyadri Fund I"; "Western Ghats Ventures" is a firm Anita has no mapping to.

  Background:
    Given it is "2026-12-02 10:00" in India
    And the fund "Sahyadri Fund I" of "Sahyadri Capital" has LPs Kiran and Meera, each with a commitment
    And "Western Ghats Ventures" has a fund "Western Ghats Fund II"
    And "Anita" may Login as the LP user of "Kiran"

  # SUP-H1 — Happy path: support still edits the settings of a firm it is mapped to
  Scenario: Support opens the settings of a firm it is mapped to
    Given "Anita" is signed in on the website with their code
    When I open the settings page of the firm of "Kiran"
    Then I see the firm settings form

  # SUP-2 — Error case: support cannot open the settings of a firm it is not mapped to
  Scenario: Support cannot open the settings of an unmapped firm
    Given "Anita" is signed in on the website with their code
    When I open the settings page of the other firm
    Then I am refused with Access Denied

  # SUP-4 — Error case: support cannot edit a folder of an unmapped firm
  Scenario: Support cannot edit a folder of an unmapped firm
    Given "Anita" is signed in on the website with their code
    When I open the edit page of the other firm's fund folder
    Then I am refused with Access Denied

  # SUP-1 — Error case: acting as Kiran, support cannot open another firm's access right
  Scenario: Support acting as an LP cannot open another firm's access right
    Given the other firm's fund is shared with one of its own investors
    And "Anita" is signed in on the website with their code
    When I use Click To Login on the admin page of the LP user of "Kiran"
    And I open the access right of the other firm's fund
    Then I am refused with Access Denied

  # SUP-X1 — Edge case: acting as Kiran, support cannot open the settings of a firm Kiran has nothing to do with
  Scenario: Support acting as an LP cannot open another firm's settings
    Given "Anita" is signed in on the website with their code
    When I use Click To Login on the admin page of the LP user of "Kiran"
    And I open the settings page of the other firm
    Then I am refused with Access Denied
