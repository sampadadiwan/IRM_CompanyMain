@rack_test @documents @smoke
Feature: Folder
  Can create and view a folder as a company

Scenario Outline: Create new folder
  Given there is a user "<user>" for an entity "<entity>"
  Given the entity has a folder "name=Test Folder"
  Then the folder should have no owner
  Then the folder should have no access_rights
  And there exists a deal "name=Test Deal" for my company
  Given there is an existing investor "" with "1" users
  Given the investors are added to the deal
  Then the deal document folder should be created
  Then the deal data room should be created
  Then the deal data room should have the correct access_rights
  Given there is an existing investor "" with "1" users
  Given the investors are added to the deal
  Then the deal data room should have the correct access_rights
  Given there is a child folder in the data room
  Then the child folder should have the correct access_rights


  Examples:
  	|user	    |entity               |
  	|  	        |entity_type=Company  |
    |  	        |entity_type=Company  |



Scenario Outline: Add and delete cascading access rights to folder
  Given there is a user "<user>" for an entity "<entity>"
  Given the entity has a folder "name=Test Folder"
  Then the folder should have no owner
  Then the folder should have no access_rights
  Given the folder has children "<child_folders>"
  Given each folder has "2" documents
  And there is an independent access_right for another user on folder "<independent_folder>"
  And there is an independent access_right for the same user on folder "<child_folders>"
  When the root folder is given access rights
  Then the child folders should have the same access rights
  And the documents should have the same access rights
  And folder "<independent_folder>" should still have the independent access_right
  And the user should have the access_rights in their cache
  When the root folder access right is deleted
  Then the child folders access_rights should be deleted
  And the documents access_rights should be deleted
  And folder "<independent_folder>" should still have the independent access_right
  And folder "<child_folders>" should not have the same user independent access_right
  And the user should have no cascading access_rights in their cache

  Examples:
  	|user	    |entity               | child_folders | independent_folder |
  	|  	        |entity_type=Company  | A/B/C/D       | A                  |
    |  	        |entity_type=Company  | X/Y/Z         | X                  |

Scenario Outline: Cascading access rights reach nested grandchild folders without re-triggering redundant jobs
  # Regression test: replicate_to used to dup the cascade flag onto every replicated folder
  # access right, so each descendant folder's copy would re-trigger its own FolderAccessJob
  # for a subtree the original job already covered end-to-end.
  Given there is a user "<user>" for an entity "<entity>"
  Given the entity has a folder "name=Test Folder"
  Then the folder should have no owner
  Given the folder has children "<child_folder>"
  And folder "<child_folder>" has sub-folders "<grandchild_folder>"
  Given each folder has "1" documents
  Given I am tracking FolderAccessJob enqueues
  When the root folder is given access rights
  Then FolderAccessJob should have been enqueued "1" times
  And the child folders should have the same access rights
  And the documents should have the same access rights

  Examples:
  	|user	    |entity               | child_folder | grandchild_folder |
  	|  	        |entity_type=Company  | F2           | F3                 |

Scenario Outline: Cannot Update a folder's name
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given the entity has a folder "name=Test Folder"
  Then the folder should have no owner
  Then the folder should have no access_rights
  Given the folder has children "<child_folders>"
  And folder "B" has sub-folders "<sub_folders_for_B>"
  Then I update the folder's name

  Examples:
    |user     |entity               | child_folders | sub_folders_for_B | new_name       |
    |         |entity_type=Company  | A/B/C/D       | B1/B2/B3          | Updated Folder |


Scenario Outline: Create new deal document folder
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the deals page
  When I have Boards Permissions
  When I create a new deal "<deal>"
  Then I should see the "<msg>"
  And an deal should be created
  And an document folder should be present
  Then I edit the name of the deal
  Then Path of folder and children should change

  Examples:
    |user       |entity               |deal                             |msg  |
    |           |entity_type=Company  |name=Series A;amount_cents=10000 |Deal was successfully created|
    |           |entity_type=Company  |name=Series B;amount_cents=12000 |Deal was successfully created|

Scenario Outline: Deal has wrong folder path
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the deals page
  When I have Boards Permissions
  When I create a new deal "<deal>"
  Then I should see the "<msg>"
  And an deal should be created
  And an document folder should be present
  Then I mock the folder path to be wrong
  Then UpdateDocumentFolderPathJob job is triggered
  Then Path of folder and children should change

  Examples:
    |user       |entity               |deal                             |msg  |
    |           |entity_type=Company  |name=Series A;amount_cents=10000 |Deal was successfully created|
    |           |entity_type=Company  |name=Series B;amount_cents=12000 |Deal was successfully created|
