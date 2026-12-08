@funds @security
Feature: Support signed in as an LP sees only that LP's records (coverage review 2026-12-08, access.md gap 1)
  A CapHive support user who uses Login as on an LP gets the LP's own rights only (PE1). Today
  ApplicationPolicy#permissioned_employee? ends in `else support?`, and User#support? is true while
  support_user_id is set (the acting session) or the user holds the support role. So for any record
  outside the user's own firm, the employee branch answers "yes" for support — whatever the firm and
  whatever the support user's client mappings.
  People: Anita (CapHive support, authenticator) from the two-factor cast; Kiran and Meera, LPs of
  "Sahyadri Fund I" at "Sahyadri Capital"; "Western Ghats Ventures", a firm Anita has no mapping to.

  Background:
    Given it is "2026-12-02 10:00" in India
    And the fund "Sahyadri Fund I" of "Sahyadri Capital" has LPs Kiran and Meera, each with a remittance and a distribution payment
    And "Western Ghats Ventures" has a fund "Western Ghats Fund II"
    And "Anita" may Login as the LP user of "Kiran"

  # FUNDS-COV-1 — Happy path: acting as Kiran, support opens Kiran's own remittance (the acting session works)
  Scenario: Support acting as an LP opens that LP's own remittance
    Given "Anita" is signed in on the website with their code
    When I use Click To Login on the admin page of the LP user of "Kiran"
    And I open the remittance page of "Kiran"
    Then I see Kiran's remittance and not Meera's

  # FUNDS-COV-2 — Error case: acting as Kiran, support cannot open Meera's remittance by URL
  Scenario: Support acting as an LP cannot open another LP's remittance
    Given "Anita" is signed in on the website with their code
    When I use Click To Login on the admin page of the LP user of "Kiran"
    And I open the remittance page of "Meera"
    Then I am refused with Access Denied

  # FUNDS-COV-3 — Error case: acting as Kiran, support cannot open a fund of a firm Kiran has nothing to do with
  Scenario: Support acting as an LP cannot open another firm's fund
    Given "Anita" is signed in on the website with their code
    When I use Click To Login on the admin page of the LP user of "Kiran"
    And I open the page of the other firm's fund
    Then I am refused with Access Denied

  # FUNDS-COV-4 — Error case: signed in as herself, support cannot open a fund of a firm she is not mapped to
  Scenario: Support without a mapping cannot open another firm's fund
    Given "Anita" is signed in on the website with their code
    When I open the page of the other firm's fund
    Then I am refused with Access Denied
