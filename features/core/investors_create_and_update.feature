@core @import @notification
Feature: Investor — creating and updating stakeholders
  Can create and view an investor as a company

Scenario Outline: Create new investor
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should be created
  And I should see the investor details on the details page

  Examples:
  	|user	      |entity               |investor     |msg	|
  	|  	        |entity_type=Company  |category=LP |Stakeholder was successfully created|
    |  	        |entity_type=Company  |category=LP |Stakeholder was successfully created|

@rack_test
Scenario Outline: Investor email validation error
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  Then I should see the "<msg>"

  Examples:
  	|user	      |entity               |investor     |msg	|
    |  	        |entity_type=Company  |category=LP;primary_email=abcg@gmail.com,xyz@yahoo.com |is invalid|
    |  	        |entity_type=Company  |category=LP;primary_email=abcg@gmail.com:xyz@yahoo.com |is invalid|
    |  	        |entity_type=Company  |category=LP;primary_email=abcg|is invalid|

Scenario Outline: Create new investor
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should be created
  And I should see the investor details on the details page

  Examples:
  	|user	      |entity               |investor     |msg	|
  	|  	        |entity_type=Company  |category=LP |Stakeholder was successfully created|
    |  	        |entity_type=Company  |category=LP |Stakeholder was successfully created|


Scenario Outline: Update investor
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  When I update the investor "<investor_update>"
  Then I should see the "<msg>"
  Then I should see the investor details on the details page

  Examples:
  	|user	      |entity               |investor    | investor_update  | msg	|
  	|  	        |entity_type=Company  |category=LP | tag_list=Cool    | Stakeholder was successfully updated|
    |  	        |entity_type=Company  |category=LP | tag_list=Cool    | Stakeholder was successfully updated|


Scenario Outline: Create new investor from exiting entity
  Given Im logged in as a user "first_name=Mohith" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor entity "<investor>"
  And I am at the investor page
  When I create a new investor "<investor>" for the existing investor entity
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should not be created
  And I should see the investor details on the details page

  Examples:
  	|entity              |investor                         |msg	|
  	|entity_type=Company |investor_name=Accelo;primary_email=a@b.c   |Stakeholder was successfully created|
    |entity_type=Company |investor_name=Bearings;primary_email=a@b.c |Stakeholder was successfully created|
