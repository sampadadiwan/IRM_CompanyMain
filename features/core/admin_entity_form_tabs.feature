@core
Feature: The admin entity form is split into tabs
  Admin › Entities › Edit holds some 80 fields (the entity's and its entity setting's), so they are grouped
  into tabs (EntityDashboard::FORM_TABS). It stays one form: Save submits every tab, and a field that stops
  the save is never left in a closed tab.

  Background:
    Given a CapHive super admin is editing an entity in the admin panel

  # Happy path: changes made in two tabs are saved together
  @javascript
  Scenario: One save keeps the changes of every tab
    Then the admin entity tab "General" is open
    When I fill the admin entity field "url" with "https://tabs.example.com"
    And I open the admin entity tab "Email & WhatsApp"
    And I fill the admin entity setting "from_email" with "ops@tabs.example.com"
    And I save the admin entity form
    Then the entity is saved with url "https://tabs.example.com" and from email "ops@tabs.example.com"

  # Edge case: the server refuses a field in another tab than the one saved from (mailbox: 30 characters at most)
  @javascript
  Scenario: A refused save opens the tab with the error
    When I open the admin entity tab "Email & WhatsApp"
    And I fill the admin entity setting "mailbox" with "a-mailbox-name-longer-than-thirty-characters"
    And I open the admin entity tab "Features"
    And I save the admin entity form
    Then the admin entity tab "Email & WhatsApp" is open
    And the admin entity tab "Email & WhatsApp" shows 1 field to correct
    And the entity's mailbox is not changed

  # Edge case: the browser refuses a field in a closed tab (Jarvis limits start at 1)
  @javascript
  Scenario: A value the browser refuses opens its tab
    When I open the admin entity tab "AI & Jarvis"
    And I fill the admin entity setting "jarvis_sessions_per_day" with "0"
    And I open the admin entity tab "General"
    And I save the admin entity form
    Then the admin entity tab "AI & Jarvis" is open

  # Edge case: a field nobody placed in a tab still shows
  @rack_test
  Scenario: A field without a tab goes to Other
    Then an admin entity field that no tab lists is shown in the "Other" tab
