@documents @notification
Feature: Document — creating documents
  Can create and view a document as a company

Scenario Outline: Create new document
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given the entity has a folder "name=Test Folder"
  And I am at the documents page
  When I create a new document "<document>"
  Then I should see the "Document was successfully saved"
  And an document should be created
  And I should see the document details on the details page
  And I should see the document in all documents page

  Examples:
  	|user	    |entity               |document                                     |
  	|  	        |entity_type=Company  |name=Q1 Summary;download=true;printing=false |
    |  	        |entity_type=Company  |name=Strategy;download=true;printing=true    |

Scenario Outline: Create document with as_of date shows in the document grid
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given the entity has a folder "name=Test Folder"
  And I am at the documents page
  When I create a new document "<document>" with as_of "<as_of>"
  Then I should see the "Document was successfully saved"
  And the document should have as_of date "<as_of>"
  And the document grid should show the as_of date for the document

  Examples:
    |user  |entity               |document                                      |as_of      |
    |      |entity_type=Company  |name=Q1 Statement;download=true;printing=false|2025-03-31 |
    |      |entity_type=Company  |name=Annual Report;download=false;printing=true|2024-12-31 |

Scenario Outline: Check Document File validation
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given the entity has a folder "name=Test Folder"
  And I am at the documents page
  When I create a new document "<document>" with no file
  Then I should see the document file validation error on creation
  Given I click on "Close"
  Given I upload a valid file for the document
  And I click on "Save"
  Then I should see the "Document was successfully saved"
  Given I go to edit the document
  And I fill the document form
  And I click on "Save"
  Then I should see the "Document was successfully saved"
  Given I remove the file from the document
  Given I go to edit the document
  And I fill the document form
  And I click on "Save"
  Then I should see the document file validation error on update
  Given I upload a valid file for the document
  And I click on "Save"
  Then I should see the "Document was successfully saved"
  And I should see the document details on the details page
  And I should see the document in all documents page

  Examples:
  	|user	    |entity               |document                                     |
    |  	        |entity_type=Company  |name=Strategy;download=true;printing=true    |


Scenario Outline: Create new document with folder access
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given the entity has a folder "name=Test Folder"
  Given the folder has access rights "<access_rights>"
  And I am at the documents page
  When I create a new document "<document>" in folder "Test Folder"
  Then I should see the "Document was successfully saved"
  And an document should be created
  Then the document should have the same access rights as the folder

  Examples:
  	|user	    |entity               |document                   |access_rights	|
  	|  	      |entity_type=Company  |name=Q1 Summary|access_type=Folder;access_to_category=Lead Investor|
    |  	      |entity_type=Company  |name=Strategy  |access_type=Folder;access_to_category=Board|

Scenario Outline: Create new document with folder access later
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given the entity has a folder "name=Test Folder"
  Given the entity has a child folder "name=Child Folder"
  And I am at the documents page
  When I create a new document "<document>" in folder "Child Folder"
  Then I should see the "Document was successfully saved"
  And an document should be created
  Given the folder has access rights "<access_rights>"
  Then the document should have the same access rights as the folder

  Examples:
  	|user	    |entity               |document                   |access_rights	|
  	|  	      |entity_type=Company  |name=Q1 Summary|access_type=Folder;access_to_category=Lead Investor;cascade=true|
    |  	      |entity_type=Company  |name=Strategy  |access_type=Folder;access_to_category=Board;cascade=true|
