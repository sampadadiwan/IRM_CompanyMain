@documents
Feature: Folders list
  The Folders list (/folders) pages on the server with pagy, 10 folders a page, instead of loading every
  folder into the browser. Search and the column sorts run on the server, so they reach folders on
  every page, and "All Folders", the search and the sort stay as the user moves between pages.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And the entity has 12 folders named "Batch 01" to "Batch 12"

  # FL1 — Happy path: the first page shows 10 folders in path order; the rest are on page 2
  Scenario: The folders list shows 10 folders a page
    When I open the folders list
    Then the folders list should show 10 folders
    And the folders list should show "Batch 01" but not "Batch 12"
    When I go to the next page of the folders list
    Then the folders list should show "Batch 12" but not "Batch 01"

  # FL2 — Happy path: search runs on the server, so it finds a folder that is not on the first page
  Scenario: Search finds a folder on a later page
    When I open the folders list
    And I search the folders list for "Batch 12"
    Then the folders list should show 1 folders
    And the folders list should show "Batch 12" but not "Batch 01"

  # FL3 — Edge case: a column sort covers every folder and starts again from the first page
  Scenario: Sorting by name sorts across every page
    When I open the folders list
    And I go to the next page of the folders list
    And I sort the folders list by "Name" descending
    Then the first folder in the folders list should be "Batch 12"
    And the folders list should be on page 1

  # FL4 — Edge case: "All Folders" and the search stay when moving to the next page
  Scenario: All Folders and the search are kept between pages
    Given the entity has 12 folders named "Batch 13" to "Batch 24"
    When I open the folders list
    And I click on "All Folders"
    And I search the folders list for "Batch"
    And I go to the next page of the folders list
    Then the folders list should show "Batch 11" but not "Batch 01"
    And the folders list should still show all folders and the search "Batch"

  # FL5 — Error case: a search with no match says so rather than showing an empty table
  Scenario: A search with no match says why the list is empty
    When I open the folders list
    And I search the folders list for "No such folder"
    Then the folders list should show 0 folders
    And the folders list should say no folders match "No such folder"

  # FL6 — Edge case: a page past the end (a stale bookmark, or a list that has since shrunk) shows the last page
  Scenario: A page past the end shows the last page
    When I open page 9 of the folders list
    Then the folders list should be on page 2
    And the folders list should show "Batch 12" but not "Batch 01"
