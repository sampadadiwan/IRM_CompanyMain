@core @import @notification
Feature: Investor — email changes and the investor entity
  Can create and view an investor as a company



Scenario: Investor Entity Update
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the deals page
  When I have Boards Permissions
  When I create a new deal "<deal>"
  Then I should see the "<msg>"
  And an deal should be created
  Given I click on the Add Item and create a new Stakeholder "investor_name=Good Investor;primary_email=goodinv@email.com" and save
  Given I click on the Add Item and select "<investor1>" Investor and save
  Given I give deal access to "<investor1>"
  Given Investor "Good Investor" has a user with email "good1@email.com"
  Given the investor has investor notice entry
  Given there is another user "first_name=Investor" for another entity "entity_type=Investor"
  And I update the investors investor entity id
  Then investor entity id should be updated in expected objects


  Examples:
  |user	      |entity               |deal                             |msg	| investor1 |
  |  	        |entity_type=Company  |name=Series A;amount_cents=10000 |Deal was successfully created|Good Investor|

@rack_test
Scenario Outline: Email change creates new entity
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  And I update the investor email to "new@example.com"
  Then I should see the "Stakeholder was successfully updated"
  Then a new entity should have been created with email "new@example.com"
  Then the investor should now be linked to the entity with email "new@example.com"

  Examples:
    |user |entity               |investor    |
    |     |entity_type=Company  |category=LP |

@rack_test
Scenario Outline: Email change links to existing entity
  Given an entity exists with email "existing@example.com"
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  And I update the investor email to "existing@example.com"
  Then I should see the "Stakeholder was successfully updated"
  Then the investor should now be linked to the entity with email "existing@example.com"

  Examples:
    |user |entity               |investor    |
    |     |entity_type=Company  |category=LP |

@rack_test
Scenario Outline: Email update to same entity is a no-op
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  Then I remember the current investor entity
  And I update the investor email to "old@example.com"
  Then the investor entity should still be the same

  Examples:
    |user |entity               |investor                                       |
    |     |entity_type=Company  |category=LP;primary_email=old@example.com      |

@rack_test
Scenario Outline: Email change blocked when stakeholder has users
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  And the investor has an investor access for user "<user_email>"
  Then I remember the current investor entity
  And I update the investor email to "new@example.com"
  Then I should see the "cannot be changed because this stakeholder has users"
  Then the investor primary email should still be "old@example.com"
  Then the investor entity should still be the same
  And no entity should exist with email "new@example.com"

  Examples:
    |user |entity               |investor                                  | user_email       |
    |     |entity_type=Company  |category=LP;primary_email=old@example.com | blocked@test.com |

Scenario Outline: Edit Email button hidden when stakeholder has users
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  And the investor has an investor access for user "<user_email>"
  And I visit the edit page for the investor
  Then I should not see the Edit Email button
  Then I should see the "cannot be changed because this stakeholder has users"

  Examples:
    |user |entity               |investor                                  | user_email      |
    |     |entity_type=Company  |category=LP;primary_email=old@example.com | locked@test.com |


@rack_test
Scenario: Check Account Entry parent name
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given there is another entity "name=Another Entity;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR;unit_types=Series A,Series B,Series C1" for the entity
  And there is a feeder fund "SAAS Fund Feeder" of the fund
  And Given I upload an investors file for the fund
  Given There are account entries with parent as investors
  Given There are Account Entries in another entity with parent as investors
  When I update the Investor names
  Then The account entries must have updated parent name
  And The account entries in another entity must not have updated parent name
