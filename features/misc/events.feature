Feature: Events
	Creates events affiliated to any module, in a popup on the calendar

Scenario Outline: Create an event for deal
	Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  And I am at the deals page
  When I have Boards Permissions
  When I create a new deal "<deal>"
  Then I should see the "<msg>"
  And an deal should be created
  And I create an event for deal
  And I add an event for today's date
  And I click on the Sample Event and validate the event creation

  Examples:
  	|user	      |entity               |deal                             |msg	|
  	|  	        |entity_type=Company  |name=Series A;amount_cents=10000 |Deal was successfully created|
    |  	        |entity_type=Company  |name=Series B;amount_cents=12000 |Deal was successfully created|

Scenario: Add, edit and delete an event from the deal calendar popup
	Given Im logged in as a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  And I am at the deals page
  When I have Boards Permissions
  When I create a new deal "name=Series C;amount_cents=10000"
  Then I should see the "Deal was successfully created"
  And an deal should be created
  When I open the calendar for the deal
  And I click add on today in the month calendar
  And I save the event "Board prep" ending before it starts
  Then I should see the event error "must be on or after the start"
  When I save the event "Board prep" from 10:00 to 11:30 with a follow-up task
  Then I should see "Event was successfully created."
  And the calendar should show the event "Board prep"
  And the event "Board prep" should have 1 follow-up task due today
  When I open the event "Board prep" on the calendar
  Then the event popup should show "Board prep" and the deal
  When I edit the event title to "Board prep v2"
  Then I should see "Event was successfully updated."
  And the calendar should show the event "Board prep v2"
  And the event "Board prep v2" follow-up task should read "Board prep v2"
  When I open the event "Board prep v2" on the calendar
  And I delete the event from its popup
  Then I should see "was deleted"
  And the calendar should not show the event "Board prep v2"
  And there should be no events or event tasks

Scenario: An all-day event sits in the week view's all-day strip
	Given Im logged in as a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  And I am at the deals page
  When I have Boards Permissions
  When I create a new deal "name=Series D;amount_cents=10000"
  Then I should see the "Deal was successfully created"
  And an deal should be created
  When I open the calendar for the deal
  And I click add on today in the month calendar
  And I save the all-day event "Offsite"
  Then I should see "Event was successfully created."
  When I switch the calendar to the week view
  Then the all-day strip should show the event "Offsite"
