@documents @notification
Feature: Document — deal and secondary-sale documents
  Can create and view a document as a company

Scenario Outline: Add deal document
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there exists a deal "<deal>" for my company
  Given there is an existing investor "" with "1" users
  Given the investors are added to the deal
  And I visit the deal details page
  When I click the last "Documents" link
  When I create a new document "<document>" in folder "Overview"
  And an document should be created
  And an email must go out to the investors for the document
  And the deal document details must be setup right
  And I visit the deal details page
  When I click the last "Documents" link
  And I should see the document in all documents page

Examples:
  	|user	      |entity               |deal          |document	       |
  	|  	        |entity_type=Company  |name=Series A |name=Deal Summary;send_email=true|
    |  	        |entity_type=Company  |name=Series B |name=Deal Details;send_email=true|

Scenario Outline: Add deal investor document
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And there exists a deal "<deal>" for my company
  Given there is an existing investor ""
  And there are "1" deal_investors for the deal
  And I visit the deal investor details page
  When I create a new document "<document>"
  And an document should be created
  And the deal investor document details must be setup right
  And I visit the deal investor details page
  And I should see the document in all documents page

Examples:
  	|user	      |entity               |deal          |document	       |
  	|  	        |entity_type=Company  |name=Series A |name=Deal Summary|
    |  	        |entity_type=Company  |name=Series B |name=Deal Details|


Scenario Outline: Add Sale documents
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the sales page
  Given there is a sale "<sale>"
  Given there is an existing investor "" with "1" users
  Given the investors are added to the sale
  When I visit the sale details page
  When I click the tab "Documents"
  When I create a new document "<document>"
  And an document should be created
  And an email must go out to the investors for the document
  And the sale document details must be setup right
  And I visit the sale details page
  When I click the tab "Documents"
  And I should see the document in all documents page


  Examples:
  	|user	      |entity               |sale             |document	|
  	|  	        |entity_type=Company  |name=Grand Sale  |name=Doc1111;send_email=true|
    |  	        |entity_type=Company  |name=Winter Sale |name=Doc2222;send_email=true|


Scenario Outline: Add Offer documents
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is a sale "<sale>"
  Given there is an existing investor "" with "1" users
  Given the investors are added to the sale
  Given there are offers "quantity=50;approved=true" for the sale
  When I visit the offer details page
  When I click the tab "Documents"
  When I create a new document "<document>"
  And an document should be created
  Then the offer document details must be setup right
  And I visit the offer details page
  When I click the tab "Documents"
  And I should see the document in all documents page

  Examples:
  	|user	      |entity               |sale             |document	|
  	|  	        |entity_type=Company  |name=Grand Sale  |name=Doc1111|
    |  	        |entity_type=Company  |name=Winter Sale |name=Doc2222|


Scenario Outline: Add Interest documents
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is a sale "<sale>"
  Given there is an existing investor "" with "1" users
  Given the investors are added to the sale
  Given there are offers "quantity=50;approved=true" for the sale
  Given there are "1" interests "quantity=50;short_listed_status=short_listed" for the sale
  When I visit the interest details page
  When I click the tab "Documents"
  When I create a new document "<document>"
  And an document should be created
  Then the interest document details must be setup right
  When I visit the interest details page
  When I click the tab "Documents"
  And I should see the document in all documents page

  Examples:
  	|user	      |entity               |sale             |document	|
  	|  	        |entity_type=Company  |name=Grand Sale  |name=Doc1111|
    |  	        |entity_type=Company  |name=Winter Sale |name=Doc2222|
