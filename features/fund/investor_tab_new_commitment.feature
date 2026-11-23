@rack_test
Feature: New Commitment from a stakeholder's Commitments tab
  The stakeholder page has no fund in context, so New Commitment first asks which fund and then
  opens the usual commitment form with the stakeholder already selected.

Scenario: New Commitment lists the funds and opens the form for the chosen fund and stakeholder
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And there is a fund "name=Alpha Fund" for the entity
  And there is a fund "name=Beta Fund" for the entity
  And there is a stakeholder "Acme LP" for the entity
  When I open the stakeholder's Commitments tab
  Then the New Commitment menu lists the funds "Alpha Fund, Beta Fund"
  When I choose "Beta Fund" from the New Commitment menu
  Then the new commitment form is for "Beta Fund" with "Acme LP" selected

Scenario: A fund's own Commitments list keeps its single New Commitment button
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  And the user has role "company_admin"
  And there is a fund "name=Alpha Fund" for the entity
  When I open the fund's Commitments list
  Then I should not see the New Commitment fund menu
