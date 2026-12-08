@core @notification
Feature: Dropdown buttons with tooltips
  A dropdown button can show a hover tooltip and still close when the page is clicked

Scenario: E3 Send Document closes on an outside click and keeps its tooltip
  Given Im logged in as a user "" for an entity "name=Urban;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a document "name=Side Letter" in the entity's root folder
  When I visit the document page
  And I open the "Send Document" dropdown
  Then the "Send Document" dropdown should be open
  When I click on the page body
  Then the "Send Document" dropdown should be closed
  When I hover the "Send Document" dropdown button
  Then I should see the tooltip "Email this document to the people who can see it, using one of your Send Document notifications"

Scenario: E4 Preview Notifications closes on an outside click and keeps its tooltip
  Given Im logged in as a user "" for an entity "entity_type=Company"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an approval "title=Test approval" for the entity
  Given the investors are added to the approval
  When I visit the approval response page
  And I open the "Preview Notifications" dropdown
  Then the "Preview Notifications" dropdown should be open
  When I click on the page body
  Then the "Preview Notifications" dropdown should be closed
  When I hover the "Preview Notifications" dropdown button
  Then I should see the tooltip "See the emails this investor receives, opened in a new tab. Nothing is sent."

@rack_test
Scenario: X1 No view puts a tooltip on a dropdown toggle
  Then no view template has a tag with both a dropdown toggle and a tooltip

Scenario: X2 A dropdown toggle given a tooltip at runtime still closes on an outside click
  Given Im logged in as a user "" for an entity "name=Urban;entity_type=Investment Fund"
  When a dropdown toggle with a tooltip is added to the page
  Then the added dropdown toggle has no tooltip
  When I open the added dropdown
  Then the added dropdown should be open
  When I click on the page body
  Then the added dropdown should be closed

Scenario: E6 A tooltip first set up when its menu opens stays off while that menu is open
  Given Im logged in as a user "" for an entity "name=Urban;entity_type=Investment Fund"
  When a dropdown toggle whose tooltip is not set up yet is added to the page
  And I open the late dropdown
  And I hover the late dropdown's label
  Then I should not see the tooltip "Late tooltip"
  And the late dropdown should be open
