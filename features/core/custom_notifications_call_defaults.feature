@notification @core @import
Feature: CustomNotifications — call-specific and fund-level defaults
  Test behavior of the Custom Notifications


@import
Scenario Outline: Capital call notification falls back to the fund-level default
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
  Given there is a custom notification "<fund_default>" in place for the Fund for Calls
  Then when the capital call is approved
  And the capital call notifications are sent
  And notification should be sent "true" to the remittance investors for "<fund_default>"
  Then the remittance investors should receive an email with subject including "<subject>"

  Examples:
    | fund_default                                                                    | subject                        |
    | subject=Fund default remittance notice;email_method=notify_capital_remittance   | Fund default remittance notice |


@import
Scenario Outline: Capital call specific notification overrides the fund-level default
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
  Given there is a custom notification "<fund_default>" in place for the Fund for Calls
  Given there is a custom notification "<call_specific>" in place for the Call
  Then when the capital call is approved
  And the capital call notifications are sent
  Then the remittance investors should receive an email with subject including "<subject>"

  Examples:
    | fund_default                                                                    | call_specific                                                                   | subject                       |
    | subject=Fund default remittance notice;email_method=notify_capital_remittance   | subject=Call specific remittance notice;email_method=notify_capital_remittance  | Call specific remittance notice |


@import
Scenario: Capital call notifications tab offers only a call-specific notification option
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
  Given I open the capital call notifications tab
  Then the new notification dropdown should offer "New Call Notification"
  And the new notification dropdown should not offer "New Fund Notification"
  And the new notification dropdown should not offer "New Distribution Notification"
  When I click "New Call Notification" in the new notification dropdown
  Then the custom notification form should target owner_type "CapitalCall" and for_type ""
  And the custom notification form title should include "Call Notification"


@import
Scenario Outline: Creating a call-specific notification warns when the fund already has a default for that email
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
  Given there is a custom notification "<fund_default>" in place for the Fund for Calls
  Given I open the capital call notifications tab
  When I click "New Call Notification" in the new notification dropdown
  When I select "Notify capital remittance" as the notification email type
  Then I should see a warning that the fund default will be overridden
  When I select "Notify capital remittance payment" as the notification email type
  Then I should not see a warning about overriding the fund default

  Examples:
    | fund_default                                                                    |
    | subject=Fund default remittance notice;email_method=notify_capital_remittance   |
