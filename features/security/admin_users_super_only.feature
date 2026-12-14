@security @ops
Feature: The admin panel's user and access write actions are for super users only (LA2)
  In /admin a support user keeps the read-only list and show pages, but cannot create, edit or remove a
  user, an investor access or an access right there: a password set from the admin form signed someone
  into a client's account with no Login as allowlist and no support.signed_in_as event, and the Roles
  field granted any role but super. A super user (with a mapping to the firm) still edits users, on a
  form that no longer offers Password or Entity; Roles stays (Admin::ApplicationController#authorize_resource,
  UserPolicy#admin_update?, InvestorAccessPolicy#admin_create?, UserDashboard::FORM_ATTRIBUTES_EDIT).
  Brief: docs/security/privilege_login_as_signed_links_fixes.md (LA2).
  People and firms: the two-factor cast (features/step_definitions/shared/two_factor_required_steps.rb) —
  Anita (support) and Sam (super) at CapHive; Arjun (employee) at Sahyadri Capital, whose LP is
  Priya Family Office.

  Background:
    Given it is "2026-12-02 10:00" in India

  # LA2-X1 — Edge case: a support user cannot change a client user's password in the admin panel (no Edit link; the edit form and a direct update are refused)
  Scenario: LA2-X1 Support cannot set a client user's password in the admin panel
    Given "Anita" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Anita" is signed in on the website with their code
    When I open the admin page of user "Arjun"
    Then the page offers no Edit link
    When "Anita" opens the admin edit form of "Arjun" directly
    Then the direct request is refused with "Access Denied"
    When "Anita" sends a new password "N3w-Passw0rd!2026" for "Arjun" in the admin panel
    Then the direct request is refused with "Access Denied"
    And the password of "Arjun" is still "password"

  # LA2-X2 — Edge case: a support user cannot add a role to a user in the admin panel
  Scenario: LA2-X2 Support cannot add a role in the admin panel
    Given "Anita" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Anita" has a website session
    When "Anita" sends the role "company_admin" for "Arjun" in the admin panel
    Then the direct request is refused with "Access Denied"
    And "Arjun" does not hold the "company_admin" role

  # LA2-X3 — Edge case: a support user cannot create or approve an investor access in /admin/investor_accesses
  Scenario: LA2-X3 Support cannot create or approve an investor access in the admin panel
    Given "Anita" may Login as users of "Sahyadri Capital"
    And "Sahyadri Capital" has the LP "Priya Family Office" with a pending access for "pending.lp@priya-family-office.test"
    And "Anita" has a website session
    When "Anita" creates an approved access for "new.lp@priya-family-office.test" on the LP in the admin panel
    Then the direct request is refused with "Access Denied"
    And no investor access for "new.lp@priya-family-office.test" exists
    When "Anita" approves the pending access in the admin panel
    Then the direct request is refused with "Access Denied"
    And the pending access is still not approved

  # LA2-H1 — Happy path: a super user mapped to the firm edits the fields left on the admin form; Password and Entity are gone, Roles stays
  Scenario: LA2-H1 Super user edits a user in the admin panel
    Given "Sam" has set up the authenticator app
    And "Sam" may Login as users of "Sahyadri Capital"
    And the people "Arjun" exist
    And "Sam" is signed in on the website with their code
    When I open the admin page of user "Arjun"
    And I press the Edit link on this page
    Then the admin edit form offers Roles but no Password or Entity field
    When I save the first name "Arjunan" on the edit form
    Then I should see "User was successfully updated."
    And the first name of "Arjun" is "Arjunan"
