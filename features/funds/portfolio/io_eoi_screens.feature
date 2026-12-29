# The opportunity and interest screens as refreshed (openspec/changes/io-eoi-screen-refresh/review.md): who may do
# what after approval, what an investor sees and when, and the quick filters.
@funds
Feature: Opportunity and interest screens
  The raise is 2,000,000. Harbor asked for 1,000,000, Lena for 2,000,000 and Cedar for 1,000,000.

  Scenario: Quick filters, the search and the name links lead to the right records
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    And an interest of 50000 from "Delta" is waiting
    And another opportunity "Closed Deal" whose last date has passed
    When I open the opportunities list
    Then the quick filters are "All 2, Open 1, Closed 1, Allocations locked 0"
    When I choose the quick filter "Closed"
    Then the opportunities listed are "Closed Deal"
    When I choose the quick filter "All"
    And I search the opportunities for "north"
    Then the opportunities listed are "Northstar Robotics"
    And the card of "Northstar Robotics" says "1 waiting"
    When I follow the name "Northstar Robotics"
    Then the quick filters are "All 4, Awaiting approval 1, Approved 3, Allocated 0, Set by hand 0"
    When I choose the quick filter "Awaiting approval"
    Then the interests listed are "Delta"
    When I follow the name "Delta"
    Then I am on the interest of "Delta"

  Scenario: An approved interest can be allocated by hand, and nobody is told again
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    When I choose Set allocation in the menu of "Harbor"
    And I type 900000 and see a share of "90%"
    And I save the open row of "Harbor"
    Then "Harbor" is still approved with 900000 set by hand
    And no email went out about it

  Scenario: The firm verifies, opens the data room and links a KYC after approval
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    And "Harbor" and "Lena" each have a KYC
    When I open the interest of "Harbor"
    And I press "Mark as verified" and confirm
    Then the page and the record of "Harbor" are now "verified"
    When I press "Open data room" and confirm
    Then the page and the record of "Harbor" are now "show_data_room"
    When I link the KYC of "Harbor" on the page
    Then the interest of "Harbor" uses the KYC of "Harbor"
    # Another investor's KYC is refused, however it is sent
    When I post the KYC of "Lena" for the interest of "Harbor"
    Then the interest of "Harbor" uses the KYC of "Harbor"
    # None of it is the investor's to do
    When the LP "Harbor" is signed in
    Then posting those changes for "Harbor" is refused

  Scenario: An investor withdraws an interest until it is approved
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    And an interest of 50000 from "Delta" is waiting
    When the LP "Delta" is signed in
    And they withdraw their interest in the opportunity
    Then "Delta" has no interest left
    When the LP "Harbor" is signed in
    Then "Harbor" cannot withdraw their approved interest

  Scenario: An SPV firm's investor sees their allocation once allocations are locked
    Given I am the admin of an SPV firm
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    When I run Allocate on the opportunity
    Then the allocations are Harbor 500000.00, Lena 1000000.00 and Cedar 500000.00
    And "Harbor" sees "Being worked out" as what they get, on every page and in the data
    When the opportunity's allocations are locked
    Then "Harbor" sees "50%" as what they get, on every page and in the data

  Scenario: Another firm's investor sees their allocation at once, as before
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    When I run Allocate on the opportunity
    Then the allocations are Harbor 500000.00, Lena 1000000.00 and Cedar 500000.00
    And "Harbor" sees "50%" as what they get, on every page and in the data

  Scenario: The notice popup counts who is told, and the list names investors without a contact
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And "Harbor" has access to the opportunity
    And "Quiet Capital", an investor without a contact, has access to the opportunity
    When I choose "Tell them it is open" under Notify investors
    Then the notice popup says "1 contact at 1 investor"
    When I confirm with "Send"
    Then I should see the "The notice is being sent"
    And the list of who gets notified shows "Harbor" with an email and "Quiet Capital" with "No contact"

  Scenario: Notes and documents on an interest, and what its investor can see of them
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    When I open the interest of "Harbor"
    Then its tabs are "Documents, Notes, Tasks", each with an icon
    And its empty Documents tab says so once
    When I write the note "Wants a side letter" on the interest
    Then the Notes tab of "Harbor" lists "Wants a side letter"
    When I upload the document "Subscription Form" to the interest of "Harbor"
    And a generated document "Draft Agreement" on the interest of "Harbor" awaits approval
    And I open the interest of "Harbor"
    Then the Documents tab lists "Subscription Form, Draft Agreement"
    # The investor: the shared document only, and no note by any route
    When the LP "Harbor" is signed in
    And I open the interest of "Harbor"
    Then its tabs are "Documents, Tasks", each with an icon
    And the Documents tab lists "Subscription Form"
    And I can open the document "Subscription Form" but not "Draft Agreement"
    And the note "Wants a side letter" is refused to me by its list, its page and its data
    And I cannot write a note on the interest of "Harbor"
    And the side panel of the interest of "Harbor" is refused to me
    # Another investor in the same opportunity gets none of it, nor does another firm
    When the LP "Lena" is signed in
    Then the interest of "Harbor" and its document "Subscription Form" are refused to me
    When Sam, who works for another firm, is signed in
    Then the interest of "Harbor" and its document "Subscription Form" are refused to me

  Scenario: Every tab of the opportunity page has an icon
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    When I open the page of the opportunity
    Then its tabs are "Interests, Documents, Overview, Manage", each with an icon
    And Manage offers "Tasks, Notes, Events, Access Rights, Notifications", each with an icon and a line about it
    And its empty Documents tab says so once
    When I open the tab "Events" under Manage
    Then the events calendar of the opportunity is shown

  Scenario: Q opens the side panel of an interest, and what is added there shows in its tabs too
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    When I open the interest of "Harbor"
    And I open the tabs "Notes, Tasks, Documents" of the page
    And I press the key "q"
    Then the Quick view "Notes" section should say "No notes yet"
    When I click "Add" in the Quick view "Notes" section
    And I type the quick note "Asked for the data room"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Harbor"
    And the Quick view "Notes" section should list, in order, "Asked for the data room"
    When I click "Add" in the Quick view "Tasks" section
    And I type the quick task "Send Harbor the side letter"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Task added to Harbor"
    And the Quick view "Tasks" section should list, in order, "Send Harbor the side letter"
    When I click "Add" in the Quick view "Documents" section
    And I choose the quick document file "investor_access.xlsx"
    Then the popup warns that "Harbor" will see the document
    When I name the quick document "Term Sheet"
    And I click "Add document" in the popup
    Then the popup should close and the page should say "Document added to Harbor"
    And the Quick view "Documents" section should list, in order, "Term Sheet"
    When I press the key "q"
    Then Quick view should be closed
    And the tabs of the page show the note "Asked for the data room", the task "Send Harbor the side letter" and the document "Term Sheet" without a reload
    And all three are kept on the interest of "Harbor"

  Scenario: Q opens the side panel of an opportunity
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    When I open the page of the opportunity
    And I open the tab "Notes" under Manage
    And I press the key "q"
    And I click "Add" in the Quick view "Notes" section
    And I type the quick note "Board meets on Friday"
    And I press "Ctrl+Enter" in the popup
    Then the popup should close and the page should say "Note added to Northstar Robotics"
    And the Quick view "Notes" section should list, in order, "Board meets on Friday"
    # Also in the page's own Notes, and never to an investor
    When I press the key "q"
    Then the notes list should hold "Board meets on Friday"
    When the LP "Harbor" is signed in
    Then the preview of the opportunity shows neither Manage nor the note "Board meets on Friday"

  Scenario: Every item of an interest's row menu works, also on an interest with custom fields
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And an interest of 500000 from "Delta" is waiting
    And I hold the Approver role
    And the interest of "Delta" holds custom fields as MySQL stores them
    When I choose "Show" in the row menu of "Delta"
    Then I am on the interest of "Delta"
    And each item of the row menu of "Delta" does its work:
      | item                | confirm          | then                    |
      | Mark as verified    | Mark as verified | verified is true        |
      | Clear verified mark | Clear mark       | verified is false       |
      | Open data room      | Open data room   | show_data_room is true  |
      | Close data room     | Close data room  | show_data_room is false |
      | Approve             | Approve          | approved is true        |
      | Unapprove           | Unapprove        | approved is false       |
    And the interests grid shows "Delta" as "Not yet" under Verified
    When I choose "Mark as verified" in the row menu of "Delta"
    And I confirm with "Mark as verified"
    Then the interests grid shows "Delta" as "Verified" under Verified
    When I change the amount of "Delta" to 600000 from its row menu
    And I choose "Set allocation" in the row menu of "Delta"
    And I save an allocation of 250000 in the open row of "Delta"
    Then "Delta" has 250000 set by hand and keeps its custom fields
    And the investor "Delta" has no Verified column
