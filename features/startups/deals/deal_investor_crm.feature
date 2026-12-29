@startups
Feature: Deal investor CRM
  On the deal's investor grid the fund team sees each investor's next open task, records why an
  investor declined, and nudges several investors at once.
  openspec/changes/add-deal-investor-crm

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Company"
    And the user has role "company_admin"
    And there is an existing investor ""
    And there exists a deal "name=CRM Deal;amount_cents=100000" for my company
    And the deal has investors named "Asha Capital, Birch Fund"

  Scenario: The grid shows the task due first, and where nothing is planned
    Given the deal investor "Asha Capital" has these open tasks:
      | details                 | due |
      | Undated follow up       |     |
      | Send revised term sheet | -5  |
      | Book the site visit     | 9   |
    When I visit the deal list view
    Then the "next_task" cell for "Asha Capital" should show "Send revised term sheet +2 more"
    And the "next_task_due" cell for "Asha Capital" should show "5 days overdue"
    And the "next_task" cell for "Birch Fund" should show "Add Task"

  Scenario: A task added from the grid shows in the row once the panel is closed
    When I visit the deal list view
    And I click "Add Task" in the grid for "Birch Fund"
    And I fill in the task details with "Call about the data room" and save
    And I close the investor panel
    Then the "next_task" cell for "Birch Fund" should show "Call about the data room"

  Scenario: Declining in the grid records the reason, and the chart counts it
    When I visit the deal list view
    And I change the status of "Asha Capital" to "Declined" in the grid
    And I give the decline reason "Timing" with the comment "Next year perhaps"
    Then "Asha Capital" should be declined for "Timing" with the comment "Next year perhaps"
    When I visit the deal list view
    Then the decline reasons card should count 1 investor

  Scenario: A refused decline says why and keeps the popup open; a full, multi-line comment is saved
    When I visit the deal list view
    And I change the status of "Asha Capital" to "Declined" in the grid
    And I try to decline for "Timing" with a comment of 501 characters over several lines
    Then the decline popup should say "Decline comment is too long"
    When I try to decline for "Timing" with a comment of 500 characters over several lines
    Then "Asha Capital" should be declined with the whole comment

  Scenario: Cancelling the reason puts the old status back
    When I visit the deal list view
    And I change the status of "Asha Capital" to "Declined" in the grid
    And I cancel the decline reason
    Then the "status" cell for "Asha Capital" should show "Active"
    And "Asha Capital" should still be "Active"

  Scenario: The edit form asks for a reason too, and going back to Active clears it
    When I visit the deal list view
    And I open the row actions menu for "Asha Capital"
    And I choose "Edit" from the row actions menu
    And I save the panel form with status "Declined" and no reason
    Then the panel form should say a decline reason is needed
    When I save the panel form with status "Declined" and reason "Terms"
    Then "Asha Capital" should be declined for "Terms" with the comment ""
    When I open the edit form from the panel
    And I save the panel form with status "Active" and no reason
    Then "Asha Capital" should have no decline reason

  Scenario: Bulk Nudge emails each investor separately and skips those who cannot be emailed
    Given "Asha Capital" has a deal contact "asha@asha.example"
    And "Asha Capital" has a deal contact "off@asha.example" with emails switched off
    And "Birch Fund" has a deal contact "kyc@birch.example" following only "KYC"
    When I visit the deal list view
    And I tick "Asha Capital" and "Birch Fund" and click Bulk Nudge
    Then the nudge popup should email "asha@asha.example" and skip "Birch Fund"
    When I send the nudge
    Then only "asha@asha.example" should be nudged, addressed to "Asha Capital"

  Scenario: A skipped investor's users open from the nudge popup
    When I visit the deal list view
    And I tick "Asha Capital" and "Birch Fund" and click Bulk Nudge
    And I open the users of "Birch Fund" from the nudge popup
    Then the panel should show the Users tab of "Birch Fund"

  Scenario: An investor never receives the firm's internal notes
    Given "Asha Capital" was declined for "Valuation too high"
    And "Asha Capital" has a deal contact "asha@asha.example"
    When I open the audit trail of "Asha Capital"
    Then the audit trail should mention "Valuation too high"
    When I sign in as "asha@asha.example" and fetch the deal investor "Asha Capital"
    Then the response should name "Asha Capital" but not mention "Valuation too high"
    When I open the audit trail of "Asha Capital"
    Then the audit trail should not mention "Valuation too high"
    And the investor should not be able to nudge

  Scenario: The task board opens inside the investor's Tasks tab
    Given the deal investor "Asha Capital" has these open tasks:
      | details             | due |
      | Book the site visit | 9   |
      | Old reminder        | 3   |
    When I visit the deal list view
    And I open the tasks of "Asha Capital" from the grid
    And I switch the Tasks tab to "Board"
    Then I should see "Book the site visit" in the "Todo" board column
    And the investor panel should still be open on the deal
    When I drag the "Book the site visit" board card to the "In Progress" column
    Then I should see "Book the site visit" in the "In Progress" board column
    When I add the task "Send the deck" from the board
    Then I should see "Send the deck" in the "Todo" board column
    When I delete the "Old reminder" card from the board
    Then I should not see "Old reminder" in the "Todo" board column
    When I choose "Show All" from the board actions
    Then I should see "Send the deck" in the "Todo" board column
    And the investor panel should still be open on the deal
    When I switch the Tasks tab to "List"
    Then the panel should list the task "Book the site visit"
    And the investor panel should still be open on the deal
