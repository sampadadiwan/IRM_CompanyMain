@core
Feature: Phone-only quick bar and action sheet
  On a phone (below 768px) a row of action buttons on a show or index page becomes a quick bar:
  up to 2 of its plain buttons as icon tiles, plus "More", which opens a slide-up sheet holding the
  rest as grouped cards (each dropdown a titled card, destructive actions last in a red card, a
  search box when the list is long). A row of at most 3 plain buttons becomes 3 tiles and no More.
  On a desktop the row is exactly what the server rendered - this feature is the guard for that.
  Code: app/javascript/controllers/mobile_actions_controller.js, app/assets/stylesheets/custom/mobile_actions.scss,
  app/assets/stylesheets/custom/mobile_tables.scss (list "10 ▾ / Search" row on one line)

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the user has role "approver"
    And there is an existing investor "" with "1" users
    And there is a fund "name=Alpha Fund I" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And each investor has a "verified" kyc linked to the commitment
    And the entity's capital call journeys are seeded
    And the fund has capital call template
    And there is a capital call "percentage_called=10"

  # D1 — Edge case: desktop width; the row keeps its buttons and no bar or sheet is built
  Scenario: Desktop show page keeps its buttons in the row
    Given my browser is 1680 pixels wide
    When I open the capital call page
    Then the capital call actions row shows its buttons in place: Edit, Delete, Actions
    And the capital call actions row has no phone quick bar

  # M1 — Happy path: phone width; Edit is a tile, Delete and the Actions menu go behind More
  Scenario: Phone show page turns its buttons into a quick bar and sheet
    Given my browser is 390 pixels wide
    When I open the capital call page
    Then the capital call quick bar shows the tiles "Edit" and "More"
    When I tap More in the capital call actions row
    Then the phone sheet has a card titled "Actions" and lists "Approve"
    And the phone sheet shows "Delete" in its red card at the end

  # M2 — Edge case: an action tapped from the sheet still runs through its confirmation popup
  Scenario: A moved button still asks for confirmation
    Given my browser is 390 pixels wide
    When I open the capital call page
    And I tap More in the capital call actions row
    And I tap "Delete" in the phone sheet
    Then the confirmation popup is shown

  # M3 — Edge case: rotating to desktop width puts every button back in the row
  Scenario: Widening the window restores the row
    Given my browser is 390 pixels wide
    When I open the capital call page
    And my browser is 1680 pixels wide
    Then the capital call actions row shows its buttons in place: Edit, Delete, Actions
    And the capital call actions row has no phone quick bar

  # D2 / M4 — index header: desktop keeps its buttons; a phone never shows more than 2 tiles before More
  Scenario: Index page header buttons become tiles only on a phone
    Given my browser is 1680 pixels wide
    When I open the fund's capital calls list
    Then the list header shows its buttons in place: New Call, Upload, Download
    When my browser is 390 pixels wide
    Then the list header quick bar shows the tiles "Analytics", "New Call" and "More"
    When I tap More in the list header
    Then the phone sheet lists "Upload" and "Download"

  # D3 — Edge case: the phone stylesheets (quick bar + list search row) can never reach desktop -
  # all of each sits in the phone media query
  Scenario: The phone stylesheets only apply below 768px
    Then every rule in the phone-only stylesheets is inside the phone media query
