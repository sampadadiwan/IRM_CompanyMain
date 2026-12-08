@funds
Feature: Employee fund access
  A company admin opens an employee's user page -> Fund Access, ticks several funds and grants
  access to all of them at once. The screen only ADDS access: funds the employee already has
  are shown locked, and their permissions are never changed here.

Background:
  Given Im logged in as a user "first_name=Admin" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Alpha Fund" for the entity
  Given there is a fund "name=Beta Fund" for the entity
  Given there is a fund "name=Gamma Fund" for the entity
  Given my firm has the employee "Ravi" with read access to the fund "Alpha Fund"

@javascript
Scenario: Grant an employee several funds in one go
  When I go to the users list
  And I click Fund Access for "Ravi" on the users list
  Then the fund "Alpha Fund" is shown as already granted and locked
  When I tick the funds "Beta Fund,Gamma Fund" on the Fund Access screen
  And I tick the fund access permission "Update"
  And I click "Grant access" on the Fund Access screen
  Then the grant popup lists the funds "Beta Fund,Gamma Fund"
  When I confirm the grant in the fund access popup
  Then I should see the notice "now has access to 2 more funds"
  And the employee "Ravi" has fund access to "Beta Fund,Gamma Fund" with "read,update"
  And the employee "Ravi" still has only "read" on the fund "Alpha Fund"

Scenario: A company admin needs no fund-by-fund access
  Given my firm has the company admin "Priya"
  When I open the Fund Access screen for the employee "Priya"
  Then I should see the Fund Access note that company admins already see every fund

Scenario: A fund from another company cannot be granted
  Given there is a fund "Other Co Fund" in another company
  When I submit Fund Access for the employee "Ravi" with the funds "Other Co Fund"
  Then the employee "Ravi" has no fund access to "Other Co Fund"
  And Fund Access answers with the alert "Nothing was granted"

Scenario: An employee of another company cannot be managed
  Given there is an employee "Outsider" in another company
  When I open the Fund Access screen for the employee "Outsider"
  Then I should not be on the Fund Access screen

@javascript
Scenario: Grant a fund advisor several funds in one go
  Given the entity has the investor advisors feature enabled
  Given my firm has the fund advisor "Sirius" with the allowed roles "employee"
  When I open the advisor page for "Sirius"
  Then I should see the Fund Access button
  When I go to the advisors list
  And I click Fund Access for "Sirius" on the advisors list
  Then I should see the Fund Access screen for an advisor
  When I tick the funds "Beta Fund,Gamma Fund" on the Fund Access screen
  And I tick the fund access permission "Update"
  And I click "Grant access" on the Fund Access screen
  Then the grant popup lists the funds "Beta Fund,Gamma Fund"
  When I confirm the grant in the fund access popup
  Then I should see the notice "now has access to 2 more funds"
  And the advisor "Sirius" has fund access to "Beta Fund,Gamma Fund" in my firm

Scenario: An advisor who acts only as an investor gets no Fund Access screen
  Given the entity has the investor advisors feature enabled
  Given my firm has the fund advisor "Lena" with the allowed roles "investor"
  When I open the advisor page for "Lena"
  Then I should not see the Fund Access button
  When I go to the advisors list
  Then "Lena" has no Fund Access button on the advisors list
