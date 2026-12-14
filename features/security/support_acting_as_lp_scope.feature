@funds @security
Feature: Support signed in as an LP sees only that LP's records (coverage review 2026-12-08, access.md gap 1)
  A CapHive support user who uses Login as on an LP gets the LP's own rights only (PE1).
  ApplicationPolicy#permissioned_employee? used to end in `else support?`, true for a whole Login-as
  session and for any support user, whatever the firm. Since 2026-12-08 it ends in
  support_mapped_to_firms?: outside the user's own firm only support on its own role with a live
  mapping gets in, and a Login-as session never does.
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
