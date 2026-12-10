@core
Feature: New / Edit Stakeholder User opens in a popup
  On a stakeholder's Users tab, New Users and a user's Edit open the form as a
  popup over the page (layouts/_frame_popup + frame_popup_controller.js) instead
  of pushing it in above the users. Opened as its own page the form is still a
  page.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And there is an existing investor ""

  # H1 — New Users opens a popup; Save closes it and adds the user
  Scenario: New Users opens a popup, and saving adds the user
    Given I am at the stakeholder details page
    When I click on "New Users"
    Then the "New Stakeholder User" popup should be open
    When I fill the investor access form with "email=cfo@lp.com;first_name=Jane;last_name=Cfo;approved=false"
    And I save the popup form
    Then the form popup should be closed
    And I should see the "Added cfo@lp.com to investor users"

  # H2 — Edit on a user opens the same popup; Save closes it and redraws the user
  Scenario: Edit opens a popup, and saving updates the user
    Given there is a contact "cfo@lp.com" named "Jane Cfo" for the investor
    And I am at the stakeholder details page
    When I click on "Edit" for the investor access for "cfo@lp.com"
    Then the "Edit Stakeholder User" popup should be open
    When I fill the investor access form with "approved=false;cc=ops@lp.com"
    And I save the popup form
    Then the form popup should be closed
    And I should see the "Updated cfo@lp.com"
    And the contact "cfo@lp.com" should have cc "ops@lp.com"

  # H3 — Close dismisses the popup and saves nothing
  Scenario: Closing the popup saves nothing
    Given I am at the stakeholder details page
    When I click on "New Users"
    Then the "New Stakeholder User" popup should be open
    When I fill the investor access form with "email=cfo@lp.com;first_name=Jane;last_name=Cfo;approved=false"
    And I close the form popup
    Then the form popup should be closed
    And no investor access should exist for "cfo@lp.com"

  # E1 — Edge case: a save the server refuses keeps the popup open with the
  # reason (only the popup's body frame is re-rendered, and it still submits
  # as the inline form — see investor_accesses/new.html.erb)
  Scenario: A refused save keeps the popup open and shows why
    Given there is an existing investor advisor user
    And I am at the stakeholder details page
    When I click on "New Users"
    And I fill the investor access form with the existing investor advisor user's details
    And I save the popup form
    Then the "New Stakeholder User" popup should show "cannot be added as investor access from this page"
    And no investor access should exist for the investor advisor user

  # E2 — Edge case: opened as its own page, the form is a page, not a popup
  Scenario: The standalone new user page is not a popup
    When I visit the standalone new user page for the investor
    Then the form should be on the page, not in a popup
