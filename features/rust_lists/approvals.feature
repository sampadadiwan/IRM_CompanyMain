# The Approvals (/approvals) and the responses to them (/approval_responses), on Rails or with RUST=true on the Rust app: see funds.feature.
# Neither has a filter panel: both are sorted, searched and paged in the browser. Not here: making, approving and answering (features/core/approval.feature).
@core
Feature: Approvals and approval responses lists
  The lists show what the firm asked its investors to approve, and what they answered.

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And my firm asks for the approvals "Annual Accounts, Budget Change, Key Person"
    And the approval "Budget Change" of my firm was answered:
      | investor       | status   |
      | Alpha Partners | Approved |
      | Beta Partners  | Rejected |
    And the approval "Key Person" of my firm was answered:
      | investor       | status   |
      | Gamma Partners | Pending  |

  Scenario: A company admin reads, searches, sorts the approvals and changes the columns
    Given another firm asks for the approvals "Someone Elses Approval"
    When I open the "/approvals" page
    Then the page should come from the app being tested
    And the "approvals" table headings should be "Entity, Title, Due Date, Responses Status"
    # The newest first
    And the "approvals" list should show "Key Person, Budget Change, Annual Accounts" in this order
    And the "approvals" list should show "Key Person" and not "Someone Elses Approval"
    And in the "approvals" list the row "Budget Change" should have "Approved : 1 Rejected : 1 Pending : 0" under "Responses Status"
    And the row "Budget Change" of the "approvals" list should have the buttons "Show"
    And I should see the "New Approval" button above the list
    When I search the DataTables list for "budget"
    Then the "approvals" list should show only "Budget Change"
    When I clear the DataTables search
    And I sort the "approvals" list by "Title"
    Then the "approvals" list should show "Annual Accounts, Budget Change, Key Person" in this order
    When I sort the "approvals" list by "Title"
    Then the "approvals" list should show "Key Person, Budget Change, Annual Accounts" in this order
    When I open the columns panel
    And I remove the column "entity_name"
    And I add the column "Locked"
    And I save the columns
    Then the "approvals" table headings should include "Locked"
    When I open the "/approvals" page
    Then the page should come from the app being tested
    And the "approvals" table headings should be "Title, Due Date, Responses Status, Locked"

  Scenario: A company admin reads, searches, sorts the responses and changes the columns
    Given another firm asks for the approvals "Someone Elses Approval"
    And the approval "Someone Elses Approval" of another firm was answered:
      | investor         | status   |
      | Outside Partners | Approved |
    When I open the "/approval_responses" page
    Then the page should come from the app being tested
    And the "approval_responses" table headings should be "Investor, Tag, Response By, Status, Updated On"
    And the "approval_responses" list should show "Alpha Partners, Beta Partners, Gamma Partners" and not "Outside Partners"
    And in the "approval_responses" list the row "Beta Partners" should have "Rejected" under "Status"
    And the row "Alpha Partners" of the "approval_responses" list should have the buttons "Show, Edit"
    And I should not see the "New Approval Response" button above the list
    When I search the DataTables list for "gamma"
    Then the "approval_responses" list should show only "Gamma Partners"
    When I clear the DataTables search
    And I sort the "approval_responses" list by "Investor"
    Then the "approval_responses" list should show "Alpha Partners, Beta Partners, Gamma Partners" in this order
    When I sort the "approval_responses" list by "Investor"
    Then the "approval_responses" list should show "Gamma Partners, Beta Partners, Alpha Partners" in this order
    # One approval's responses; its count cards narrow the list
    When I open the responses to the approval "Budget Change"
    Then the page should come from the app being tested
    And the "approval_responses" list should show "Alpha Partners, Beta Partners" and not "Gamma Partners"
    And I should see the "New Approval Response" button above the list
    When I click the response card "Rejected"
    Then the "approval_responses" list should show "Beta Partners" and not "Alpha Partners"
    And the page should come from the app being tested
    When I open the columns panel
    And I remove the column "investor_tags"
    And I save the columns
    Then the "approval_responses" table headings should be "Investor, Response By, Status, Updated On"
    When I open the "/approval_responses" page
    Then the page should come from the app being tested
    And the "approval_responses" table headings should be "Investor, Response By, Status, Updated On"

  # Every approval of the firm is listed to its staff; what they may do with one depends on the access given
  Scenario: An employee sees the firm's approvals and responses, but changes only what they were given
    Given I am signed in as a plain employee of my firm
    And my firm opened the approval "Budget Change" to me with the permissions "read"
    When I open the "/approvals" page
    Then the page should come from the app being tested
    And the "approvals" list should show "Key Person, Budget Change, Annual Accounts" in this order
    And the row "Budget Change" of the "approvals" list should have the buttons "Show"
    And I should not see the "New Approval" button above the list
    When I open the "/approval_responses" page
    Then the page should come from the app being tested
    And the "approval_responses" list should show "Alpha Partners, Beta Partners, Gamma Partners" and not "Outside Partners"
    And the row "Alpha Partners" of the "approval_responses" list should have the buttons "Show, Edit"
    And the row "Gamma Partners" of the "approval_responses" list should have the buttons "Show"
