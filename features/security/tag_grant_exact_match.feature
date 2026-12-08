@core @security
Feature: A fund grant by investor tag reaches only investors carrying that exact tag (coverage review 2026-12-08, access.md gap 5)
  The Access tab's "All Stakeholders with Tag" grant is expanded once, at creation, into one right per
  matching investor (AccessRightsHelper#create_from_tag_list). The match is
  `tag_list LIKE '%Fund I%'`, a substring, so an investor tagged "Fund II" also matches "Fund I"
  and is given the fund.

  Background:
    Given the fund "Sahyadri Fund I" of "Sahyadri Capital" has investors tagged:
      | name  | tags    |
      | Kiran | Fund I  |
      | Meera | Fund II |

  # CORE-COV-1 — Error case: granting the tag "Fund I" gives the fund to Kiran only, not to Meera tagged "Fund II"
  Scenario: A grant by the tag "Fund I" does not reach an investor tagged "Fund II"
    Given I log in as the fund manager of "Sahyadri Capital"
    When I grant fund access to all stakeholders with the tag "Fund I"
    Then the fund's access rights go to "Kiran" only
    And the fund's Access list shows "Kiran" and not "Meera"
    When I log in as the LP user of "Meera"
    And I open the page of the fund
    Then I am refused with Access Denied
