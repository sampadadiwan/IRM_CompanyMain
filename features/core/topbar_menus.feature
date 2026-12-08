@core @notification
Feature: Topbar menus
  Only one topbar menu is open at a time, and each icon still shows its name on hover

Background:
  Given Im logged in as a user "" for an entity "name=Urban;entity_type=Investment Fund"

Scenario: H1 Opening the next topbar menu closes the previous one
  When I open the "Profile" topbar menu
  Then the "Profile" topbar menu should be open
  When I open the "Company" topbar menu
  Then the "Company" topbar menu should be open
  And the "Profile" topbar menu should be closed

Scenario: H2 Clicking the page closes the open topbar menu
  When I open the "Help" topbar menu
  Then the "Help" topbar menu should be open
  When I click on the page body
  Then the "Help" topbar menu should be closed

Scenario: H3 Each topbar icon shows its name on hover
  When I hover the "Notifications" topbar icon
  Then I should see the "Notifications" topbar tooltip
  When I hover the "Help" topbar icon
  Then I should see the "Help" topbar tooltip
  When I hover the "Company" topbar icon
  Then I should see the "Company menu" topbar tooltip
  When I hover the "Profile" topbar icon
  Then I should see the "Profile menu" topbar tooltip

Scenario: E1 Cycling through all four topbar menus leaves only the last one open
  When I open the "Notifications" topbar menu
  Then only the "Notifications" topbar menu should be open
  When I open the "Help" topbar menu
  Then only the "Help" topbar menu should be open
  When I open the "Company" topbar menu
  Then only the "Company" topbar menu should be open
  When I open the "Profile" topbar menu
  Then only the "Profile" topbar menu should be open

Scenario: E2 A topbar icon's tooltip does not cover its own open menu
  When I open the "Profile" topbar menu
  And I move the mouse off the topbar
  And I hover the "Profile" topbar icon
  Then I should not see the "Profile menu" topbar tooltip
  And the "Profile" topbar menu should be open

Scenario: E5 Clicking the same topbar icon again closes its menu
  When I open the "Company" topbar menu
  Then the "Company" topbar menu should be open
  When I open the "Company" topbar menu
  Then the "Company" topbar menu should be closed
