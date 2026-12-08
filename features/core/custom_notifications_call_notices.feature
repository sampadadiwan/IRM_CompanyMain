@notification @core @import
Feature: CustomNotifications — capital call notices and fund settings
  Test behavior of the Custom Notifications


@import
Scenario Outline: Capital call with custom notification
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund" 
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments.xlsx" file for "Commitments" of the fund
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital call "percentage_called=20;call_basis=Percentage of Commitment"
  Given there is a custom notification "<custom_notification_new>" in place for the Call 
  Then when the capital call is approved
  And the capital call notifications are sent
  And notification should be sent "true" to the remittance investors for "<custom_notification_new>"

  Examples:
    | custom_notification_new|
    | subject=Remittance is due for fund;email_method=notify_capital_remittance |

@import
Scenario: Capital call notification placeholder substitution
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments.xlsx" file for "Commitments" of the fund
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital call "percentage_called=20;call_basis=Percentage of Commitment"
  Given there is a custom notification with placeholders in place for the Call with email_method "notify_capital_remittance"
  Then when the capital call is approved
  And the capital call notifications are sent
  Then the capital remittance notification placeholders are resolved correctly


@import
Scenario: Capital call notification without a custom notification shows the due date as Mon dd, yyyy
  # No custom notification is set up for this call, so notify_capital_remittance.html.erb
  # falls back to its hardcoded <% else %> branch (l @capital_remittance.capital_call.due_date)
  # instead of the custom_notifications/mail partial exercised above — a distinct code path.
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund" for the entity
  And Given I upload an investors file for the fund
  Given the investors have approved investor access
  Given the fund has capital call template
  Given the investors are added to the fund
  And Given I upload "capital_commitments.xlsx" file for "Commitments" of the fund
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital call "percentage_called=20;call_basis=Percentage of Commitment"
  Then I should see the capital call details
  Then when the capital call is approved
  And the capital call notifications are sent
  Then the remittance investors should receive an email with the due date shown as Mon dd, yyyy


Scenario: Fund notifications tab offers a Call and a Distribution notification option
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund" for the entity
  Given I open the fund notifications tab
  Then the new notification dropdown should offer "New Fund Notification"
  And the new notification dropdown should offer "New Call Notification"
  And the new notification dropdown should offer "New Distribution Notification"
  When I click "New Call Notification" in the new notification dropdown
  Then the custom notification form should target owner_type "Fund" and for_type "CapitalCall"
  And the custom notification form title should include "Call Notification"

Scenario: Attachment checkboxes are hidden until attachment_names has a value
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund" for the entity
  Given I open the fund notifications tab
  When I click "New Call Notification" in the new notification dropdown
  Then the attachment checkboxes should be hidden
  When I fill in "custom_notification_attachment_names" with "Statement of Account"
  Then the attachment checkboxes should be visible
  When I fill in "custom_notification_attachment_names" with ""
  Then the attachment checkboxes should be hidden
