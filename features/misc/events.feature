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

Scenario: Fund deadlines, the remind-me icon and the calendar subscription
	Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  And there is a capital call for the entity
  When I open the fund calendar for the capital call's due date
  Then the calendar should show the capital call due date as a fund deadline
  When I switch off fund deadlines
  Then the calendar should not show the capital call deadline
  When I open the capital call and click the remind-me icon
  Then the event popup should be prefilled for the capital call
  When I save the prefilled reminder
  Then I should see "Event was successfully created."
  And the reminder event should be recorded as created from "capital_call"
  When I open the calendar subscription popup
  Then my calendar feed should list the reminder and the capital call deadline
  When I reset my calendar link
  Then my old calendar feed link should no longer work

Scenario: Side letter obligations show as fund deadlines, overdue in red, filterable and "Only mine"
	Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  And a fund with a capital commitment exists
  And there is a side letter obligation support agent
  And the fund has an approved quarterly obligation "Quarterly ESG report" due in 10 days
  And the fund has an approved one-off obligation "Annual audit letter" overdue by 5 days owned by me
  When I open the fund's calendar on the month of the obligation "Quarterly ESG report"
  Then the calendar should show the obligation "Quarterly ESG report" as a deadline
  When I open the fund's calendar on the month of the obligation "Annual audit letter"
  Then the calendar should show the obligation "Annual audit letter" as an overdue deadline
  When I switch on "Only mine" on the calendar
  Then the calendar should show the obligation "Annual audit letter" as an overdue deadline
  When I untick "Obligations (side letters & investments)" under Deadlines
  Then the calendar should not show the obligation "Annual audit letter"

Scenario: The fund page shows upcoming events on its calendar button and in Manage → Calendar
	Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  And there is a fund for my company
  And the fund has the event "IC review" in 3 days
  When I visit the fund page
  Then the fund page calendar button should show 1 upcoming item
  When I open the fund page calendar menu
  Then the menu should list "IC review" with its date on the next line
  When I open "IC review" from the fund page calendar menu
  Then the event popup should show "IC review" and the fund
  When I close the event popup
  And I open Manage → Calendar on the fund page
  Then the fund calendar should load inside the fund page showing "IC review"
  When I go to the next month inside the fund calendar
  Then the page should still be the fund page
