@funds @notification
Feature: Capital Distributions — creating distributions and fee types
  Capital Distributions fees

Scenario Outline: Create a capital distribution
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=SAAS Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR;fund_close=Second Close" for the last investor
  Given there is a AccountEntry for distribution "<income_account_entry>"
  Given there is a AccountEntry for distribution "<tax_account_entry>"
  Given there is a AccountEntry for distribution "<fv_account_entry>"
  When I create a Capital Distribution "<capital_distribution>"
  Then it should create Capital Distribution
  And the data should be correctly displayed for each Capital Distribution Payment

  Examples:
    | capital_distribution | income_account_entry | tax_account_entry | fv_account_entry |
    | title=Capital Distribution 1;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=2000000;distribution_date=2024-12-15 | name=Portfolio Cashflows;reporting_date=2024-12-02;entry_type=Income;amount_cents=100000 | name=TDS;reporting_date=2024-12-02;entry_type=Tax;amount_cents=50000 | name=FV for Redemption;reporting_date=2024-12-02;entry_type=FV For Redemption;amount_cents=10000 |



@notification
Scenario Outline: Create new capital distrbution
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
  When the capital distribution notifications are sent
  Then the investors must receive email with subject "Capital Distribution" with the document "" attached

  Examples:
  	|user	    |entity                                 |fund                 |msg	|
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund      |Fund was successfully created|
    |  	        |entity_type=Investment Fund;enable_funds=true  |name=Merger Fund    |Fund was successfully created|


Scenario Outline: Editing the distribution date cascades to all capital distribution payments, including completed ones
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users
  Given there is a fund "<fund>" for the entity
  Given the investors are added to the fund
  Given there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
  And Given the commitments have a cc "advisor@gmail.com"
  When I create a new capital distribution "cost_of_investment_cents=10000000;"
  Then I should see the capital distrbution details
  And when the capital distrbution payments are marked as paid
  When I change the capital distribution's distribution date to "2026-09-15"
  Then I should see the distribution date change warning naming all the payments
  When I confirm the distribution date change
  Then every capital distribution payment's payment date should be "2026-09-15"

  Examples:
  	|user	    |entity                                 |fund                 |
  	|  	        |entity_type=Investment Fund;enable_funds=true  |name=Test fund      |

Scenario Outline: Capital Distribution with Display Only fee type
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Display Only Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is a AccountEntry for distribution "name=Audit Entry;reporting_date=2024-12-01;entry_type=Display Only;amount_cents=99999"
  When I create a Capital Distribution "title=CD with Display Only;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  Then it should create Capital Distribution
  And the Display Only fee should not affect income_with_fees_cents
  And the Display Only fee should not affect cost_of_investment_with_fees_cents
  And the ae_audit should contain the Display Only fee details
  And the json_fields should contain the Display Only fee name with amount "99999"
  And the distribution payments should have the "Display Only" fee details

Scenario Outline: Capital Distribution with Reinvestment fee type
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Reinvestment Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is a AccountEntry for distribution "name=Dividend Reinvestment;reporting_date=2024-12-01;entry_type=Reinvestment;amount_cents=50000"
  When I create a Capital Distribution "title=CD with Reinvestment;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  Then it should create Capital Distribution
  And the reinvestment_with_fees_cents should be correctly calculated
  And the net_payable_cents should account for reinvestment correctly

Scenario Outline: Capital Distribution with Expense fee type
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Expense Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is a AccountEntry for distribution "name=Management Fees;reporting_date=2024-12-01;entry_type=Expense;amount_cents=25000"
  When I create a Capital Distribution "title=CD with Expense;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  Then it should create Capital Distribution
  And the expense should reduce the income_with_fees_cents correctly
  And the distribution payments should have the "Expense" fee details

Scenario Outline: Capital Distribution with Tax fee type
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Expense Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is a AccountEntry for distribution "name=Management Fees;reporting_date=2024-12-01;entry_type=Tax;amount_cents=50000"
  When I create a Capital Distribution "title=CD with Tax;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  Then it should create Capital Distribution
  And the tax should reduce the income_with_fees_cents correctly
  And the distribution payments should have the "Tax" fee details


Scenario: Create With Fees copies only the fee rows into a blank new distribution
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Create With Fees Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is a AccountEntry for distribution "name=Portfolio Cashflows;reporting_date=2024-12-02;entry_type=Income;amount_cents=100000"
  When I create a Capital Distribution "title=Fee Source Distribution;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  Then it should create Capital Distribution
  When I create with fees from the capital distribution
  Then the new distribution form should have a blank title with "1" fee rows pre-filled

Scenario: Distribution actions menu offers Replicate Distribution and no separate full Clone
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Replicate Distribution Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is a AccountEntry for distribution "name=Portfolio Cashflows;reporting_date=2024-12-02;entry_type=Income;amount_cents=100000"
  When I create a Capital Distribution "title=Source Distribution;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  Then it should create Capital Distribution
  Then the distribution actions menu should offer "Replicate Distribution" but not "Clone"
  When I visit the capital distributions list for the fund
  Then the distribution actions menu should offer "Replicate Distribution" but not "Clone"

# D-G1, E16 — an Investable Capital Percentage distribution: investor 1 has an entry (42%) on or before the distribution date, investor 2
# has none, so the commitment percentage (50%) is used and the stored working says so. The payment page shows the working (mock ②).
Scenario: Investable Capital Percentage distribution stores each payment's share working
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=ICP Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  Given there is an existing investor "name=Investor 2"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  And the commitment of investor 1 has an Investable Capital Percentage entry of "42" percent dated "2024-12-02"
  When I create a Capital Distribution on the Investable Capital Percentage basis "title=ICP Distribution;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  Then the payment of investor 1 should carry a share working that used the Investable Capital Percentage entry of "42" percent
  And the payment of investor 2 should carry a share working that fell back to the commitment percentage
  When I open the payment of investor 1
  Then I should see the share working card with the entry used
  When I open the payment of investor 2
  Then I should see the share working card saying the commitment percentage was used
  # Mock ②: a shot of the card itself, scrolled into view
  And I save a screenshot of the element "#distribution_share_working" as "distribution_payment_share_working"
  # B2 decision 2 — a hand-edited amount is shown alone and labelled, never as "pct of total = amount"
  Given the income of the payment of investor 2 is edited by hand to "123456"
  When I open the payment of investor 2
  Then I should see the share working card labelling the income as edited after the payment was created
  # B2 decision 3 — nobody edited the distribution: the warning blames no edit, and says what the ICP entries add to (42 + 50)
  When I open the capital distribution page
  Then I should see the totals warning without an edit and saying the payment percentages add to "92.00 %"

# D-P1 — Income raised after the payments were made: the distribution page warns that the payments no longer add up to it, and who changed
# it and when; with nothing edited there is no warning (mock ①)
Scenario: Distribution page warns when its income is no longer the sum of its payments
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Totals Warning Fund;currency=INR" for the entity
  Given there is an existing investor "name=Investor 1"
  Given there is a capital commitment of "orig_folio_committed_amount_cents=100000000;folio_currency=INR" for the last investor
  When I create a Capital Distribution "title=Totals Distribution;income_cents=10000000;cost_of_investment_cents=5000000;reinvestment_cents=0;distribution_date=2024-12-15"
  And I open the capital distribution page
  Then I should not see the totals warning
  Given the income of the distribution is changed to "12000000" after the payments were made
  When I open the capital distribution page
  Then I should see the totals warning with the payments total and the distribution's income
  # Mock ①: a shot of the warning itself, scrolled into view
  And I save a screenshot of the element "#distribution_totals_warning" as "distribution_totals_warning"
