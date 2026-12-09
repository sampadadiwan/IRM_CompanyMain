@core
Feature: Investor Access
  Create, Update, Approve and Delete Investor Access and verify turbo responses

Scenario Outline: Investor show page Investor Access turbo response checks
  Given Im logged in as a user "first_name=Mohith" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor entity "<investor>"
  And I am at the investor page
  When I create a new investor "<investor>" for the existing investor entity
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should not be created
  And I should see the investor details on the details page
  And investor access stakeholders are "not visible"
  Given I click on "New Users"
  Given I fill the investor access form with "email=test@email.com;first_name=Test1;last_name=User1;phone=1234567890;approved=false"
  Given I click on "Save"
  Then I should see the "Added test@email.com to investor users"
  And I should see the new investor access in the investor access list
  Given I "approve" the investor access for "test@email.com"
  Then I should see the "Approved test@email.com"
  Given I "unapprove" the investor access for "test@email.com"
  Then I should see the "Un-approved test@email.com"
  Given I click on "Edit" for the investor access for "test@email.com"
  Given I fill the investor access form with "approved=true;cc=somecc1@gmail.com"
  Given I click on "Save"
  Then I should see the "Updated test@email.com"
  And I should see the updated investor access in the investor access list
  Given I "delete" the investor access for "test@email.com"
  Then I should see the "Destroyed test@email.com"
  And the investor access should be removed from the investor access list


  Examples:
  	|entity              |investor                         |msg	|
  	|entity_type=Company |investor_name=Accelo1;primary_email=a@b1.c   |Stakeholder was successfully created|


Scenario Outline: Investor show page Investor Access turbo response checks
  Given Im logged in as a user "first_name=Mohith" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor entity "<investor>"
  And I am at the investor page
  When I create a new investor "<investor>" for the existing investor entity
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should not be created
  And I should see the investor details on the details page
  And investor access stakeholders are "not visible"
  Given I click on "New Users"
  Given I fill the investor access form with "email=test@email.com;first_name=Test1;last_name=User1;phone=1234567890;approved=true"
  Given I click on "Save"
  Then I should see the "Added test@email.com to investor users"
  And I should see the new investor access in the investor access list
  Given I "unapprove" the investor access for "test@email.com"
  Then I should see the "Un-approved test@email.com"
  Given I "approve" the investor access for "test@email.com"
  Then I should see the "Approved test@email.com"
  # add second IA
  Given I click on "New Users"
  Given I fill the investor access form with "email=test2@email.com;first_name=Test2;last_name=User2;phone=1234567891;approved=true"
  Given I click on "Save"
  Then I should see the "Added test2@email.com to investor users"
  And I should see the new investor access in the investor access list
  Given I click on "Edit" for the investor access for "test2@email.com"
  Given I fill the investor access form with "approved=false;cc=somecc1@gmail.com"
  Given I click on "Save"
  Then I should see the "Updated test2@email.com"
  And I should see the updated investor access in the investor access list
  Given I "delete" the investor access for "test2@email.com"
  Then I should see the "Destroyed test2@email.com"
  And the investor access should be removed from the investor access list
  # add and immediately delete third IA
  Given I click on "New Users"
  Given I fill the investor access form with "email=test3@email.com;first_name=Test3;last_name=User3;phone=1234567892;approved=true"
  Given I click on "Save"
  Then I should see the "Added test3@email.com to investor users"
  And I should see the new investor access in the investor access list
  Given I "delete" the investor access for "test3@email.com"
  Then I should see the "Destroyed test3@email.com"
  And the investor access should be removed from the investor access list

  Examples:
  	|entity              |investor                         |msg	|
  	|entity_type=Company |investor_name=Accelo2;primary_email=a@b2.c   |Stakeholder was successfully created|

Scenario Outline: All Investor Accesses page turbo response checks
  Given Im logged in as a user "first_name=Mohith" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor entity "<investor>"
  And I am at the investor page
  When I create a new investor "<investor>" for the existing investor entity
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should not be created
  And I should see the investor details on the details page
  And investor access stakeholders are "not visible"
  Given I click on "New Users"
  Given I fill the investor access form with "email=test@email.com;first_name=Test1;last_name=User1;phone=1234567890;approved=true"
  Given I click on "Save"
  Then I should see the "Added test@email.com to investor users"
  And I should see the new investor access in the investor access list
  Given I go to all investor accesses page
  And investor access stakeholders are "visible"
  And I should see the new investor access in the investor access list
  Given I "unapprove" the investor access for "test@email.com"
  Then I should see the "Un-approved test@email.com"
  Given I "approve" the investor access for "test@email.com"
  Then I should see the "Approved test@email.com"
  # add second IA
  And I should see the investor details on the details page
  And investor access stakeholders are "not visible"
  Given I click on "New Users"
  Given I fill the investor access form with "email=test2@email.com;first_name=Test2;last_name=User2;phone=1234567891;approved=true"
  Given I click on "Save"
  Then I should see the "Added test2@email.com to investor users"
  And I should see the new investor access in the investor access list
  Given I go to all investor accesses page
  And investor access stakeholders are "visible"
  And I should see the new investor access in the investor access list
  Given I click on "Edit" for the investor access for "test2@email.com"
  Given I fill the investor access form with "approved=false;cc=somecc1@gmail.com"
  Given I click on "Save"
  Then I should see the "Updated test2@email.com"
  And I should see the updated investor access in the investor access list
  Given I "delete" the investor access for "test2@email.com"
  Then I should see the "Destroyed test2@email.com"
  And the investor access should be removed from the investor access list
  # act on third IA
  And I should see the investor details on the details page
  And investor access stakeholders are "not visible"
  Given I click on "New Users"
  Given I fill the investor access form with "email=test3@email.com;first_name=Test3;last_name=User3;phone=1234567892;approved=true"
  Given I click on "Save"
  Then I should see the "Added test3@email.com to investor users"
  And I should see the new investor access in the investor access list
  Given I go to all investor accesses page
  And investor access stakeholders are "visible"
  And I should see the new investor access in the investor access list
  Given I "delete" the investor access for "test3@email.com"
  Then I should see the "Destroyed test3@email.com"
  And the investor access should be removed from the investor access list

  Examples:
  	|entity              |investor                         |msg	|
  	|entity_type=Company |investor_name=Accelo3;primary_email=a@b3.c   |Stakeholder was successfully created|

# The Users tab shows each user as a card (default), a full-width row and a grid row. Approve / edit redraw the
# user in all three, each from its own partial, so the views never disagree after switching.
Scenario Outline: Users tab switches between Cards, Rows and Grid and keeps every view up to date
  Given Im logged in as a user "first_name=Mohith" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor entity "<investor>"
  And I am at the investor page
  When I create a new investor "<investor>" for the existing investor entity
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should not be created
  And I should see the investor details on the details page
  And investor access stakeholders are "not visible"
  # Cards is the default view; a new user arrives in every view
  Then the users tab shows the "cards" view
  Given I click on "New Users"
  Given I fill the investor access form with "email=views@email.com;first_name=View;last_name=Tester;phone=1234567893;approved=false"
  Given I click on "Save"
  Then I should see the "Added views@email.com to investor users"
  And I should see the new investor access in the investor access list
  And every users view shows "views@email.com" for the investor access for "views@email.com"
  # Approve from a card: the hidden row and grid views are redrawn too
  Given I "approve" the investor access for "views@email.com"
  Then every users view shows "UnApprove" for the investor access for "views@email.com"
  # Rows view: same user, approved; unapprove from the full-width row
  When I switch the users tab to the "rows" view
  Then the users tab shows the "rows" view
  Given I "unapprove" the investor access for "views@email.com"
  Then no users view shows "UnApprove" for the investor access for "views@email.com"
  # Grid view: the grid row shows what was done in the other views
  When I switch the users tab to the "grid" view
  Then the users tab shows the "grid" view
  Given I click on "Edit" for the investor access for "views@email.com"
  Given I fill the investor access form with "approved=false;cc=viewscc@gmail.com"
  Given I click on "Save"
  Then I should see the "Updated views@email.com"
  And every users view shows "viewscc@gmail.com" for the investor access for "views@email.com"
  # The choice is remembered: a reload opens on Grid
  When I reload the page
  Then the users tab shows the "grid" view
  When I switch the users tab to the "cards" view
  Given I "delete" the investor access for "views@email.com"
  Then I should see the "Destroyed views@email.com"
  And the investor access should be removed from the investor access list

  Examples:
  	|entity              |investor                         |msg	|
  	|entity_type=Company |investor_name=Accelo5;primary_email=a@b5.c   |Stakeholder was successfully created|

Scenario Outline: Investor Access form blocks a user who holds the Investor Advisor role
  Given Im logged in as a user "first_name=Mohith" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor entity "<investor>"
  And I am at the investor page
  When I create a new investor "<investor>" for the existing investor entity
  Then I should see the "<msg>"
  And an investor should be created
  And I should see the investor details on the details page
  Given there is an existing investor advisor user
  Given I click on "New Users"
  Given I fill the investor access form with the existing investor advisor user's details
  Given I click on "Save"
  Then I should see the "belongs to a user with the Investor Advisor role and cannot be added as investor access from this page"
  And no investor access should exist for the investor advisor user

  Examples:
  	|entity              |investor                         |msg	|
  	|entity_type=Company |investor_name=Accelo4;primary_email=a@b4.c   |Stakeholder was successfully created|


@rack_test
Scenario: Edit from the show page returns to the show page
  Given Im logged in as a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given there is an existing investor ""
  And there is a contact "edit.flow@lp.com" named "Edith Flow" for the investor
  When I visit the contact page for "edit.flow@lp.com"
  And I click on "Edit"
  Then the standalone edit form should have no "Close" button
  And I fill the investor access form with "cc=teamcc@lp.com;approved=false"
  And I click on "Save"
  Then I should be back on the contact page for "edit.flow@lp.com"
  And the contact "edit.flow@lp.com" should have cc "teamcc@lp.com"

# investor_accesses.user_id is nullable and the belongs_to autosave discards a failed
# save, so a phone number refused here would produce an access row pointing at nobody —
# no exception, no error message, and a 500 on the index page afterwards.
# See User#skip_phone_validation.
@rack_test
Scenario: An access row with a phone number the form would reject still gets its portal user
  Given Im logged in as a user "" for an entity "entity_type=Company"
  And the user has role "company_admin"
  And there is an existing investor "investor_name=PhoneCo;primary_email=phone@b.c" with "0" users
  When an investor access is created for "newlp@example.com" with phone "944902587"
  Then that investor access should have a portal user
  And that portal user should have the phone number "944902587"
