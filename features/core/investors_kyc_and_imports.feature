@core @import @notification
Feature: Investor — KYC notifications and imports
  Can create and view an investor as a company

Scenario Outline: Send KYC notification
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should be created
  And I should see the investor details on the details page
  And I can send KYC reminder to approved users
  Then Notifications are created for KYC Reminders

  Examples:
    |user	      |entity               |investor     |msg	|
    |  	        |entity_type=Company  |name=valory |Stakeholder was successfully created|

Scenario Outline: Send KYC notification error
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the investor page
  When I create a new investor "<investor>"
  Then I should see the "<msg>"
  And an investor should be created
  And an investor entity should be created
  And I should see the investor details on the details page
  And I cannot send KYC reminder as no approved users are present

  Examples:
    |user	      |entity               |investor     |msg	|
    |  	        |entity_type=Company  |name=Radiant |Stakeholder was successfully created|

@import
Scenario Outline: Import investor access
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Company"
  Given the user has role "company_admin"
  And Given I upload an investors file for the company
  And Given I upload an investor access file for employees
  Then I should see the "Import in progress"
  Then There should be "7" investor access created
  And the investor accesses must have the data in the sheet



@import
Scenario Outline: Import investors
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Company"
  Given the user has role "company_admin"
  And Given I upload an investors file for the company
  Then I should see the "Import in progress"
  Then There should be "6" investors created
  And the investors must have the data in the sheet
  And Given import file "investors update.xlsx" for "Investor"
  And the investors must have the data in the sheet

@import
Scenario Outline: Import Fund investors
  Given Im logged in as a user "first_name=Test" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Tech Fund" for the entity
  And Given I upload an investors file for the fund
  Then There should be "6" investors created
  And the investors must have the data in the sheet
  And the investors must be added to the fund
