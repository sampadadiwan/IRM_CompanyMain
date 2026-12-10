@core
Feature: Grant Access and Edit Access open in a popup
  On a record's Access Rights list, Grant Access and a grant's Edit open as a
  popup (layouts/_frame_popup via access_rights/_form_shell), with the
  permissions as the user form's iOS toggles. Edit changes the four permissions
  of a grant to a specific user and nothing else.

  Background:
    Given Im logged in as a user "first_name=Ann;email=admin@example.com" for an entity "name=Acme Fund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing fund "name=Main Fund"
    And there is a user "email=emp@example.com;first_name=Emma;last_name=Stone" for the entity "name=Acme Fund"
    And the user "emp@example.com" has role "employee"

  # H1 — Grant Access opens a popup; the employee picker (select2) can be
  # searched inside it; Save closes it and grants the access
  Scenario: Grant Access opens a popup and grants an employee access
    When I open the fund's access rights
    And I click on "Grant Access"
    Then the "Grant Access" popup should be open
    # H1 — a new grant starts with Read on and the other three off
    And only the "read" permission should be switched on in the popup
    When I grant "Emma Stone" "read,update" access from the popup
    Then the form popup should be closed
    And "emp@example.com" should have "read,update" access to the fund

  # H2 — Edit on an employee grant opens a popup with the four permissions;
  # Save changes them (Create included) and redraws the row
  Scenario: Edit changes an employee's permissions
    Given I grant "create,read" access to the fund for user "emp@example.com"
    When I open the fund's access rights
    And I edit the access for "emp@example.com"
    Then the "Edit Access" popup should be open
    When I set the popup permissions to "read,update,destroy" and save
    Then the form popup should be closed
    And "emp@example.com" should have "read,update,destroy" access to the fund
    And the access row for "emp@example.com" should show "update"

  # E1 — Edge case: a stakeholder grant's permissions do nothing
  # (ApplicationPolicy reads them only from a grant to a user), so no Edit
  Scenario: A stakeholder grant offers no Edit
    Given there is an existing investor ""
    And the investor has access to the fund
    When I open the fund's access rights
    Then the stakeholder's access row should offer no Edit

  # X1 — Edge case: update reads the permissions only; a hand-made request
  # cannot re-point the grant at another user or owner
  Scenario: A forged update can only change the permissions
    Given I grant "read" access to the fund for user "emp@example.com"
    And there is a user "email=other@example.com;first_name=Otto;last_name=Other" for the entity "name=Acme Fund"
    When I open the fund's access rights
    And a forged update moves the access for "emp@example.com" to "other@example.com" with "update" permission
    Then the access for "emp@example.com" should still be on the fund with "update" access

  # E2 — Edge case: opened as its own page, Edit is a page, not a popup, and
  # its save redirects to the access right (not the popup's frame stream)
  Scenario: The standalone edit page is not a popup
    Given I grant "read" access to the fund for user "emp@example.com"
    When I visit the standalone edit page for the access
    Then the form should be on the page, not in a popup
    When I switch on the "update" permission and save the page form
    Then "emp@example.com" should have "read,update" access to the fund
    And I should be on the access right's page
