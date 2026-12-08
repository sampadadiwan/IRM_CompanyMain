@notification @core @import
Feature: CustomNotifications — distribution notifications
  Test behavior of the Custom Notifications


@notification
Scenario Outline: Capital distribution notification falls back to the fund-level default
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10000000;"
  Then I should see the capital distrbution details
  Then when the capital distrbution is approved
  Then I should see the capital distrbution payments generated correctly
  And I should be able to see the capital distrbution payments
  And when the capital distrbution payments are marked as paid
  Then the capital distribution must reflect the payments
  Given there is a custom notification "<fund_default>" in place for the Fund for Distributions
  When the capital distribution notifications are sent
  Then the investors must receive email with subject "<subject>" with the document "" attached

  Examples:
  	|user	    |entity                                         |fund                 |fund_default                                                              |subject                          |
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund       |subject=Fund default distribution notice;email_method=send_notification  |Fund default distribution notice |


@notification
Scenario Outline: Capital distribution notifications tab offers only a distribution-specific notification option
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10000000;"
  Then I should see the capital distrbution details
  Given I open the capital distribution notifications tab
  Then the new notification dropdown should offer "New Distribution Notification"
  And the new notification dropdown should not offer "New Fund Notification"
  And the new notification dropdown should not offer "New Call Notification"
  When I click "New Distribution Notification" in the new notification dropdown
  Then the custom notification form should target owner_type "CapitalDistribution" and for_type ""
  And the custom notification form title should include "Distribution Notification"

  Examples:
  	|user	    |entity                                         |fund                 |
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund       |


@notification
Scenario Outline: Creating a distribution-specific notification warns when the fund already has a default for that email
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10000000;"
  Then I should see the capital distrbution details
  Given there is a custom notification "<fund_default>" in place for the Fund for Distributions
  Given I open the capital distribution notifications tab
  When I click "New Distribution Notification" in the new notification dropdown
  Then I should see a warning that the fund default will be overridden

  Examples:
  	|user	    |entity                                         |fund                 |fund_default                                                              |
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund       |subject=Fund default distribution notice;email_method=send_notification  |


@notification
Scenario Outline: Capital distribution specific notification overrides the fund-level default
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10000000;"
  Then I should see the capital distrbution details
  Then when the capital distrbution is approved
  Then I should see the capital distrbution payments generated correctly
  And I should be able to see the capital distrbution payments
  And when the capital distrbution payments are marked as paid
  Then the capital distribution must reflect the payments
  Given there is a custom notification "<fund_default>" in place for the Fund for Distributions
  Given there is a custom notification for the capital distribution with subject "<dist_subject>" with email_method "send_notification"
  When the capital distribution notifications are sent
  Then the investors must receive email with subject "<dist_subject>" with the document "" attached

  Examples:
  	|user	    |entity                                         |fund                 |fund_default                                                              |dist_subject                  |
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund       |subject=Fund default distribution notice;email_method=send_notification  |Distribution specific notice  |
