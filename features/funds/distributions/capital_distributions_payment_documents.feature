@funds @notification
Feature: Capital Distributions — payment documents and notifications
  Capital Distributions fees

@doc_gen @notification
Scenario Outline: Capital Distribution Payment Doc Gen
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10050000;"
  Then I should see the capital distrbution details
  Then when the capital distrbution is approved
  Then I should see the capital distrbution payments generated correctly
  And I should be able to see the capital distrbution payments
  Given the fund has a template "Distribution Template" of type "Distribution Template"
  And We Generate documents for the capital distribution
  And The distribution payment documents are approved
  Then Distribution notice should be generate for all distribution payments with verified KYC
  And the generated distribution notices have as_of set to the payment date
  And when the capital distrbution payments are marked as paid
  Then the capital distribution must reflect the payments
  When the capital distribution notifications are sent
  Then the investors must receive email with subject "Capital Distribution" with the document "Distribution Template" attached

  Examples:
  	|user	    |entity                                 |fund                 |msg	|
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund      |Fund was successfully created|

@doc_gen
Scenario Outline: Bulk distribution document generation doesn't re-query the distribution's payments per document
  # Regression guard for a memory/N+1 fix: CapitalDistributionPaymentDocGenerator used to
  # re-query and re-materialize every payment in the distribution once per document being
  # generated (O(N^2) row loads across a bulk run). With 5 payments in one distribution, the
  # fix caches that per-distribution query for the whole run instead of once per payment, so
  # the query count stays flat instead of growing with the number of payments. The count is
  # scoped to queries filtered by capital_distribution_id (excludes the per-payment folio_id
  # uniqueness check, which legitimately runs once per payment and isn't part of this fix) —
  # expect exactly 3: the model-existence check, the bulk payments load, and one distribution-
  # wide payments fetch shared across all 5 documents generated in this run.
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there are "5" existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  # This guard measures the notice generator alone: without a journey the doc job skips its
  # journey re-check (a fixed set of queries per run, covered by capital_distribution_journey.feature)
  And the entity's capital distribution journeys are removed
  When I create a new capital distribution "cost_of_investment_cents=10050000;"
  Then I should see the capital distrbution details
  Then when the capital distrbution is approved
  Then I should see the capital distrbution payments generated correctly
  Given the fund has a template "Distribution Template" of type "Distribution Template"
  Given I start counting SQL queries against "capital_distribution_payments" filtered by "capital_distribution_id" excluding "folio_id"
  When I generate distribution payment documents directly for the capital distribution
  Then the number of SELECT queries against "capital_distribution_payments" filtered by "capital_distribution_id" excluding "folio_id" should be at most "3"

  Examples:
  	|user	    |entity                                 |fund                 |
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund      |

@doc_gen @notification
Scenario Outline: Capital Distribution Payment custom notification
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10050000;"
  Then I should see the capital distrbution details
  Then when the capital distrbution is approved
  Then I should see the capital distrbution payments generated correctly
  And I should be able to see the capital distrbution payments
  Given the fund has a template "Distribution Template" of type "Distribution Template"
  Given there is a custom notification for the capital distribution with subject "Custom Dist Notification" with email_method "send_notification"
  And We Generate documents for the capital distribution
  And The distribution payment documents are approved
  Then Distribution notice should be generate for all distribution payments with verified KYC
  And when the capital distrbution payments are marked as paid
  Then the capital distribution must reflect the payments
  When the capital distribution notifications are sent
  Then the investors must receive email with subject "Custom Dist Notification" with the document "Distribution Template" attached

  Examples:
   	|user	    |entity                                 |fund                 |msg	|
   	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund      |Fund was successfully created|

@notification
Scenario Outline: Capital Distribution Payment custom notification with placeholders
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "2" users
  Given there is an existing investor "" with "2" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10050000;"
  Then I should see the capital distrbution details
  Then when the capital distrbution is approved
  Then I should see the capital distrbution payments generated correctly
  And I should be able to see the capital distrbution payments
  Given the fund has a template "Distribution Template" of type "Distribution Template"
  Given there is a custom notification with placeholders for the capital distribution with subject "Custom Dist Placeholder" with email_method "send_notification"
  And We Generate documents for the capital distribution
  And The distribution payment documents are approved
  Then Distribution notice should be generate for all distribution payments with verified KYC
  And when the capital distrbution payments are marked as paid
  Then the capital distribution must reflect the payments
  When the capital distribution notifications are sent
  Then the capital distribution notification placeholders are resolved correctly

  Examples:
    |user     |entity                                 |fund                 |msg   |
    |           |entity_type=Investment Fund;enable_funds=true  |name=Test fund      |Fund was successfully created|
