# Who sees and who changes favorites, including favorites pinned for everyone - requests that bypass the UI
# Worked examples: openspec/changes/archive/2026-11-28-entity-level-favorites/design.md#worked-examples
@security @core
Feature: Favorites access

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Horizon Capital;entity_type=Investment Fund"
  And the user has role "company_admin"
  And the firm has a user "Priya" with role "company_admin"
  And the firm has a user "Sam" with role "employee"

# X1 — Error case: a report favorite whose report the user can no longer see says so instead of opening it
@rack_test
Scenario: Report no longer visible
  Given there is a report "Big tickets — Fund II" on commitments where committed is above "10000000000"
  And "Meera" has a favorite "Big tickets" of the report "Big tickets — Fund II"
  When the report "Big tickets — Fund II" is saved for another role
  And I open the favorite "Big tickets"
  Then I see "This report is no longer available." on the favorites list

# X2 — Error case: an employee cannot delete a favorite pinned for everyone, even bypassing the UI
@rack_test
Scenario: Employee deletes a pinned favorite
  Given "Meera" has pinned a favorite "Big tickets" for "/capital_commitments?filter=true"
  When "Sam" sends a delete request for the favorite "Big tickets"
  Then the favorites request is refused
  And the favorite "Big tickets" still exists and is pinned

# X3 — Error case: an employee sending the pin option leaves their favorite "Only me"
@rack_test
Scenario: Employee sends the pin option
  Given "Sam" has a favorite "My list" for "/capital_commitments?filter=true"
  When "Sam" sends an update pinning the favorite "My list"
  Then the favorite "My list" is "Only me"

# X4 — Error case: investors and users of other firms never see a firm's pinned favorites, nor open them
@rack_test
Scenario: Investors and other firms never see pinned favorites
  Given "Meera" has pinned a favorite "Big tickets" for "/capital_commitments?filter=true"
  And the firm's investor has a user "Farah"
  And another firm has an employee "Kai"
  Then "Farah"'s favorites do not include "Big tickets"
  And "Kai"'s favorites do not include "Big tickets"
  When "Kai" opens the link of the favorite "Big tickets"
  Then the favorites request is refused

# X5 — Error case: a link outside CapHive is never saved
@rack_test
Scenario: Outside links are refused
  When "Sam" sends a request saving a favorite "Outside" for "https://example.com/x"
  Then no favorite "Outside" is saved
  When "Sam" sends a request saving a favorite "Outside" for "//example.com/x"
  Then no favorite "Outside" is saved

# X6 — Error case: another user's personal favorite can't be opened or edited
@rack_test
Scenario: Someone else's personal favorite
  Given "Meera" has a favorite "Meera's list" for "/capital_commitments?filter=true"
  When "Sam" opens the link of the favorite "Meera's list"
  Then the favorites request is refused
  When "Sam" opens the edit page of the favorite "Meera's list"
  Then the favorites request is refused
