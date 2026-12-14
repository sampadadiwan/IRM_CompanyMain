# Favorites on report pages, editing favorites, and favorites pinned for everyone
# Worked examples: openspec/changes/archive/2026-11-28-entity-level-favorites/design.md#worked-examples
@core
Feature: Favorites for reports and for everyone

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Horizon Capital;entity_type=Investment Fund"
  And the user has role "company_admin"
  And the firm has a user "Priya" with role "company_admin"
  And the firm has a user "Sam" with role "employee"
  And there is a report "Big tickets — Fund II" on commitments where committed is above "10000000000"

# H1 — Happy path: the Filter bar heart on a report page saves a report favorite named after the report
Scenario: Heart on a report page
  When I open the report "Big tickets — Fund II"
  And I click the favorites heart
  Then I should see the "Favorited!"
  And the favorite "Big tickets — Fund II" follows the report "Big tickets — Fund II"
  When I open the favorites menu
  Then my favorites menu lists "Big tickets — Fund II" under "Mine"

# H2 — Happy path: a report favorite opens the report as it is now, after the report was edited
Scenario: Report edited after favoriting
  Given "Meera" has a favorite "Big tickets" of the report "Big tickets — Fund II"
  When the report "Big tickets — Fund II" changes to committed above "20000000000"
  And I open the favorite "Big tickets"
  Then I am on the report "Big tickets — Fund II" as it is now
  And the link opened shows committed above "20000000000"

# H3 — Happy path: rename a favorite
Scenario: Rename
  Given "Meera" has a favorite "Big tickets — Fund II" of the report "Big tickets — Fund II"
  When I edit the favorite "Big tickets — Fund II"
  And I set the favorite title to "Big tickets" and save
  Then I should see the "Favorite updated."
  When I open the favorites menu
  Then my favorites menu lists "Big tickets" under "Mine"

# H4 — Happy path: a company admin pins her favorite; an employee sees it under "Pinned for everyone"
Scenario: Admin pins a favorite
  Given "Meera" has a favorite "Big tickets" of the report "Big tickets — Fund II"
  When I edit the favorite "Big tickets"
  And I pin it for everyone and save
  Then I should see the "Favorite updated."
  And the favorite "Big tickets" is "Everyone"
  When I sign in as "Sam"
  And I open the favorites menu
  Then my favorites menu lists "Big tickets" under "Pinned for everyone"
  And View All shows "Big tickets" as "Everyone"

# H5 — Happy path: the filled heart removes my favorite of the page
Scenario: Filled heart removes
  Given "Meera" has a favorite "Big tickets" of the report "Big tickets — Fund II"
  When I open the report "Big tickets — Fund II"
  Then the favorites heart says "Remove from favorites"
  When I click the favorites heart
  Then I should see the "Removed from favorites."
  And the favorites heart says "Add to Favorites"
  And there are 0 favorites titled "Big tickets"

# E1 — Edge case: a page with breadcrumbs keeps its one header heart; the Filter bar adds none
Scenario: Only one heart on a page
  Given there is a fund "name=Horizon Growth Fund II" for the entity
  When I go to fund page
  Then the page has exactly one favorites heart

# E1 — Edge case: a filtered list with breadcrumbs shows its one heart in the Filter header, beside the collapse button
Scenario: Heart in the Filter header on a filtered list with breadcrumbs
  When I open the filtered KYC list
  Then the page has exactly one favorites heart
  And the favorites heart is in the Filter header
  When I click the favorites heart
  Then I should see the "Favorited!"

# E2 — Edge case: clicking the heart again on a stale page does not save a second favorite
Scenario: Already a favorite
  When I open the report "Big tickets — Fund II"
  And I click the favorites heart
  Then I should see the "Favorited!"
  When I click the favorites heart
  Then I should see the "Already in favorites."
  And there is 1 favorite titled "Big tickets — Fund II"

# E3 — Edge case: a 1,500-character filtered link is saved whole and opens the same list
Scenario: Long filtered link
  When I open the commitments list filtered on notes containing 1400 characters
  And I click the favorites heart
  Then I should see the "Favorited!"
  And the favorite "Capital commitments" saved the whole long link
  When I open the favorite "Capital commitments"
  Then I am on the link the favorite "Capital commitments" saved

# E4 — Edge case: favoriting after changing the report's filters saves the page as seen, not the report
Scenario: Changed filters saved as a link
  When I sign in as "Sam"
  And I open the report "Big tickets — Fund II" with "q[c][1][a][0][name]=folio_id&q[c][1][p]=eq&q[c][1][v][0][value]=77" added to its link
  And I click the favorites heart
  Then I should see the "Favorited!"
  And the favorite "Capital commitments" keeps its own link
  When the report "Big tickets — Fund II" changes to committed above "20000000000"
  And I open the favorite "Capital commitments"
  Then I am on the link the favorite "Capital commitments" saved

# E5 — Edge case: paging the report (page number, page size) is still the report
Scenario: Page two is still the report
  When I open the report "Big tickets — Fund II" with "page=1&items=5" added to its link
  And I click the favorites heart
  Then I should see the "Favorited!"
  And the favorite "Big tickets — Fund II" follows the report "Big tickets — Fund II"

# E6 — Edge case: deleting the report deletes its favorites, pinned ones too
Scenario: Report deleted
  Given "Meera" has pinned a favorite "Big tickets" of the report "Big tickets — Fund II"
  And "Sam" has a favorite "Sam's tickets" of the report "Big tickets — Fund II"
  When the report "Big tickets — Fund II" is deleted
  Then there are 0 favorites titled "Big tickets"
  And there are 0 favorites titled "Sam's tickets"

# E7 — Edge case: a blank title is refused and the old title kept
Scenario: Blank title refused
  Given "Meera" has a favorite "Big tickets" of the report "Big tickets — Fund II"
  When I edit the favorite "Big tickets"
  And I set the favorite title to "" and save
  Then I should see the "Title can't be blank"
  And there is 1 favorite titled "Big tickets"

# E8 — Edge case: another company admin removes a pinned favorite; it leaves every employee's menu
Scenario: Another admin removes a pinned favorite
  Given "Meera" has pinned a favorite "Big tickets" of the report "Big tickets — Fund II"
  When I sign in as "Priya"
  And I delete the favorite "Big tickets" from View All
  Then I should see the "Removed from favorites."
  And there are 0 favorites titled "Big tickets"
  And "Sam"'s favorites do not include "Big tickets"

# E9 — Edge case: the same report can be pinned only once per firm
Scenario: Same page pinned twice
  Given "Meera" has pinned a favorite "Big tickets" of the report "Big tickets — Fund II"
  And "Priya" has a favorite "Priya's tickets" of the report "Big tickets — Fund II"
  When I sign in as "Priya"
  And I edit the favorite "Priya's tickets"
  And I pin it for everyone and save
  Then I see "Already in favorites." on the favorites list
  And the favorite "Priya's tickets" is "Only me"

# E10 — Edge case: an AI draft report's favorite cannot be pinned
Scenario: AI draft report not pinnable
  Given the report "Big tickets — Fund II" is an AI draft
  And "Meera" has a favorite "Draft tickets" of the report "Big tickets — Fund II"
  When I edit the favorite "Draft tickets"
  Then the edit form has no pin option
  And the favorite "Draft tickets" is "Only me"

# E11 — Edge case: favorites stay with the firm they were made in
Scenario: Switching firms
  Given "Sam" has a favorite "Sam's list" for "/capital_commitments?filter=true"
  When "Sam" moves to another firm
  Then "Sam"'s favorites do not include "Sam's list"

# E12 — Edge case: favorites made before pinning existed are "Only me"
Scenario: Existing favorites kept
  Given "Meera" has a favorite "Old favorite" for "/funds"
  Then View All shows "Old favorite" as "Only me"

# E13 — Edge case: a report page saved as a link before report favorites existed is still the page's favorite
Scenario: Report page saved before the release
  Given "Meera" saved the report "Big tickets — Fund II" page as the favorite "Old big tickets"
  When I open the report "Big tickets — Fund II"
  Then the favorites heart says "Remove from favorites"
  When "Meera" favorites the report "Big tickets — Fund II" again
  Then the favorite is refused as "Already in favorites."
  When I click the favorites heart
  Then I should see the "Removed from favorites."
  And there are 0 favorites titled "Old big tickets"

# E14 — Edge case: ten pins don't push my own favorites out of the menu
Scenario: Many pins keep mine in the menu
  Given the firm has 10 pinned favorites
  And "Meera" has a favorite "My funds" for "/funds"
  When I open the favorites menu
  Then my favorites menu lists "Pinned 10" under "Pinned for everyone"
  And my favorites menu lists "My funds" under "Mine"

# E15 — Edge case: hard-deleting a user (console only; the app soft-deletes) removes their favorites without an error
Scenario: Hard-deleting a user with favorites
  Given another firm "Acme Ventures" has an employee "Kai" with a personal favorite and a pinned favorite
  When the user "Kai" is deleted
  Then the user "Kai" and their favorites are gone
