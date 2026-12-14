@funds
Feature: New Commitment from a stakeholder's Commitments tab
  The stakeholder page has no fund in context. New Commitment lists the commitment form types (like
  New KYC) and opens the commitment form with the stakeholder selected, on the first fund the user may
  create in; the form's Fund select switches fund. Opened from a fund, the form has that fund selected.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And there is a fund "name=Alpha Fund" for the entity
  And there is a fund "name=Beta Fund" for the entity
  And there is a stakeholder "Acme LP" for the entity

@rack_test
Scenario: New Commitment opens the form with the stakeholder, on the first fund
  When I open the stakeholder's Commitments tab
  And I click "New Commitment" on the Commitments tab
  Then the new commitment form is for "Alpha Fund" with "Acme LP" selected
  And the new commitment Fund select lists "Alpha Fund, Beta Fund"

@javascript
Scenario: Choosing the fund reloads the form for it, keeping the stakeholder
  When I open the stakeholder's Commitments tab
  And I click "New Commitment" on the Commitments tab
  And I choose the fund "Beta Fund" on the new commitment form
  Then the new commitment form is for "Beta Fund" with "Acme LP" selected

@rack_test
Scenario: With several commitment form types, New Commitment lists them
  Given the entity has commitment form types "Domestic, Offshore"
  When I open the stakeholder's Commitments tab
  # "Default" is the form type every entity is set up with
  Then the New Commitment menu lists the form types "Default, Domestic, Offshore"
  When I choose "Offshore" from the New Commitment menu
  Then the new commitment form is for "Alpha Fund" with "Acme LP" selected
  And the new commitment form is of type "Offshore"

@rack_test
Scenario: Opened from a fund, the form has that fund selected
  When I open the fund's Commitments list
  And I click "New Commitment" on the Commitments tab
  Then the new commitment form is for "Alpha Fund" with no stakeholder selected

@rack_test
Scenario: A commitment submitted without a fund goes back to the form, asking for one
  When a new commitment for the stakeholder is submitted without a fund
  Then I am told to select a fund for the commitment
  And the new commitment form is for "Alpha Fund" with "Acme LP" selected
