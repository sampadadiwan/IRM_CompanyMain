Feature: Validation Rule Engine
  Rules fire warnings and blockers on Valuation, AllocationRun, FundRatio, CapitalCall, and CapitalRemittance records.
  Company admins can view all rules and customise them per entity via overrides.
  CapitalCall and CapitalRemittance rules are enabled by default; all other rules are disabled by default and require an entity opt-in override.

  Background:
    Given there is a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded

  # ── Valuation rules ─────────────────────────────────────────────────────────

  Scenario: Valuation date not on a quarter-end fires a warning
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-05-15;per_share_value_cents=100000"
    Then the rule "valuation_date_not_quarter_end" fires as a "warning"
    And the rule message includes "2026-05-15"

  Scenario: Valuation date on a quarter-end does not fire the date rule
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-03-31;per_share_value_cents=100000"
    Then the rule "valuation_date_not_quarter_end" does not fire

  Scenario: Large per-share increase fires a warning
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a valuation "valuation_date=2026-03-31;per_share_value_cents=100000" for the portfolio company
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-06-30;per_share_value_cents=200000"
    Then the rule "valuation_large_increase" fires as a "warning"
    And the rule message includes "50"

  Scenario: Modest per-share increase does not fire the increase rule
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a valuation "valuation_date=2026-03-31;per_share_value_cents=100000" for the portfolio company
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-06-30;per_share_value_cents=130000"
    Then the rule "valuation_large_increase" does not fire

  Scenario: Large per-share decrease fires a warning
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a valuation "valuation_date=2026-03-31;per_share_value_cents=100000" for the portfolio company
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-06-30;per_share_value_cents=30000"
    Then the rule "valuation_large_decrease" fires as a "warning"

  @javascript
  Scenario: Submitting a valuation form with a non-quarter-end date shows the warning modal
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    And the entity has opted in to all validation rules
    And there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    When I visit the new valuation page for the portfolio company
    And I fill the valuation form with date "2026-05-15" and per_share_value "100"
    And I submit the valuation form
    Then the rule validation modal appears
    And the modal shows a warning containing "not a quarter-end"
    And the modal has a "Confirm & Save" button

  @javascript
  Scenario: Confirming the warning modal saves the valuation
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    And the entity has opted in to all validation rules
    And there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    When I visit the new valuation page for the portfolio company
    And I fill the valuation form with date "2026-05-15" and per_share_value "100"
    And I submit the valuation form
    And I click "Confirm & Save" in the modal
    Then the valuation is saved successfully

  # ── AllocationRun rules ──────────────────────────────────────────────────────

  Scenario: Allocation run end date not on a quarter-end fires a warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-05-15;start_date=2026-04-01"
    Then the rule "allocation_run_date_not_quarter_end" fires as a "warning"

  Scenario: Allocation run end date on a quarter-end does not fire the date rule
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-03-31;start_date=2026-01-01"
    Then the rule "allocation_run_date_not_quarter_end" does not fire

  Scenario: Already-locked allocation run fires a blocker
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-03-31;start_date=2026-01-01;locked=true"
    Then the rule "allocation_run_already_locked" fires as a "blocker"

  Scenario: Valuation exists rule warns when portfolio companies have no recent valuation
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a portfolio investment for the fund
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_valuation_exists" fires as a "warning"
    And the rule message includes the portfolio company name

  Scenario: Valuation exists rule does not fire when all portfolio companies have recent valuations
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a portfolio investment for the fund
    And there is a valuation "valuation_date=2026-06-15;per_share_value_cents=100000" for the portfolio company
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_valuation_exists" does not fire

  Scenario: Valuation exists rule does not fire when the portfolio investment was made after the end date
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a portfolio investment for the fund dated after the end date
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_valuation_exists" does not fire

  Scenario: Valuation exists rule does not fire for a portfolio company fully exited before the end date
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a fully exited portfolio investment for the fund
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_valuation_exists" does not fire

  Scenario: FX rates rule warns when instrument uses a foreign currency and rate is missing
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=USStock;category=Unlisted;sub_category=Equity;sector=Tech;currency=USD"
    And there is a portfolio investment for the fund
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_fx_rates_exist" fires as a "warning"
    And the rule message includes "USD → INR"

  Scenario: FX rates rule does not fire when all required rates are present
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=USStock;category=Unlisted;sub_category=Equity;sector=Tech;currency=USD"
    And there is a portfolio investment for the fund
    And there is an exchange rate "from=USD;to=INR;as_of=2026-06-28" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_fx_rates_exist" does not fire

  Scenario: FX rates rule is skipped when all instruments share the fund currency
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech;currency=INR"
    And there is a portfolio investment for the fund
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_fx_rates_exist" does not fire

  # A param left blank on an entity's override means "use the rule's default" (n_days 5 here), not a
  # 0-day window that demands a rate on the end date itself
  Scenario: A blank day count on an entity override falls back to the rule's default window
    Given there is an existing portfolio company ""
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an investment instrument for the portfolio company "name=USStock;category=Unlisted;sub_category=Equity;sector=Tech;currency=USD"
    And there is a portfolio investment for the fund
    And there is an exchange rate "from=USD;to=INR;as_of=2026-06-28" for the entity
    And the entity has opted in to all validation rules
    And there is a validation rule override for "allocation_run_fx_rates_exist" with "severity_override=blocker;param_overrides=n_days:"
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_fx_rates_exist" does not fire

  Scenario: FX rates rule warns when tracking currency rate is missing
    Given there is a fund "name=RuleTestFund;currency=INR;tracking_currency=USD" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_fx_rates_exist" fires as a "warning"
    And the rule message includes "INR → USD (tracking currency)"

  Scenario: FX rates rule does not fire when tracking currency rate is present
    Given there is a fund "name=RuleTestFund;currency=INR;tracking_currency=USD" for the entity
    And there is an exchange rate "from=INR;to=USD;as_of=2026-06-28" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_fx_rates_exist" does not fire

  Scenario: Account entries rule is inactive when no names are configured
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_account_entries_exist" does not fire

  Scenario: Account entries rule warns when configured entries are missing
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a validation rule override for "allocation_run_account_entries_exist" with "param_overrides=n_days:30,account_entry_names:Management Fee"
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_account_entries_exist" fires as a "warning"
    And the rule message includes "Management Fee"

  Scenario: Account entries rule does not fire when all configured entries are present
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is an account entry "name=Management Fee;reporting_date=2026-06-20" for the fund
    And there is a validation rule override for "allocation_run_account_entries_exist" with "param_overrides=n_days:30,account_entry_names:Management Fee"
    When the validation rules are evaluated for an AllocationRun with "end_date=2026-06-30;start_date=2026-04-01"
    Then the rule "allocation_run_account_entries_exist" does not fire

  # ── FundRatio rules ──────────────────────────────────────────────────────────

  Scenario: Fund ratio end date not on a quarter-end fires a warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    When the validation rules are evaluated for a FundRatio with "end_date=2026-05-15"
    Then the rule "fund_ratio_date_not_quarter_end" fires as a "warning"


  @javascript
  Scenario: Generate fund ratios form shows warning modal for non-quarter-end date
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    And the entity has opted in to all validation rules
    And there is a fund "name=RuleTestFund;currency=INR" for the entity
    When I visit the generate fund ratios page for the fund
    And I fill the fund ratios end date with "2026-05-15"
    And I submit the fund ratios form
    Then the rule validation modal appears
    And the modal shows a warning containing "not a quarter-end"

  # ── CapitalCall rules ─────────────────────────────────────────────────────────

  Scenario: Capital call with no remittances does not fire notice rules
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" does not fire
    And the rule "capital_call_notices_not_approved" does not fire

  Scenario: Capital call with a remittance but no generated notice fires a warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance without a generated notice
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" fires as a "warning"
    And the rule "capital_call_notices_not_approved" does not fire

  Scenario: Capital call with an unapproved generated notice fires a blocker
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance with an unapproved generated notice
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_approved" fires as a "blocker"
    And the rule message includes "1 generated call notice"

  Scenario: Capital call with all notices generated and approved does not fire either rule
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance with an approved generated notice
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" does not fire
    And the rule "capital_call_notices_not_approved" does not fire

  Scenario: Capital call and remittance rules fire by default without an entity opt-in
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance without a generated notice
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" fires as a "warning"

  # E1 — Edge case: an investor with two remittances missing notices is named once
  Scenario: An investor with several remittances missing notices is named once
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has 2 remittances without a generated notice for investor "Twin Folio Investor"
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" fires as a "warning"
    And the rule "capital_call_notices_not_generated" message includes "Twin Folio Investor" exactly once

  # E2 — Edge case: 13 investors missing notices show the first 10 and "and 3 more"
  Scenario: Missing notices on many investors name the first ten and count the rest
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has remittances without a generated notice for 13 investors
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" fires as a "warning"
    And the rule message includes "Bulk Investor 01, Bulk Investor 02"
    And the rule message includes "Bulk Investor 10 and 3 more"
    And the rule "capital_call_notices_not_generated" message does not include "Bulk Investor 11"

  # E3 — Edge case: exactly 10 investors missing notices are all named, with no "more"
  Scenario: Exactly ten investors missing notices are all named
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has remittances without a generated notice for 10 investors
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" fires as a "warning"
    And the rule message includes "Bulk Investor 01, Bulk Investor 02"
    And the rule message includes "Bulk Investor 09, Bulk Investor 10."
    And the rule "capital_call_notices_not_generated" message does not include "more"

  # E4 — Edge case: 11 investors missing notices show the first 10 and "and 1 more"
  Scenario: Eleven investors missing notices name ten and one more
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has remittances without a generated notice for 11 investors
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_notices_not_generated" fires as a "warning"
    And the rule message includes "Bulk Investor 10 and 1 more"
    And the rule "capital_call_notices_not_generated" message does not include "Bulk Investor 11"

  # Open Question 6 (docs/user_guides/capital_call_actions_and_notifications_matrix.md): a fund
  # manager should learn about a missing investor subscription before they try to send anything,
  # not only when a Send Call Notification button greys out later. Approve is where that
  # proactive check now happens.
  Scenario: Capital call with an investor who has no notification subscribers fires a warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an investor with no notification subscribers
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" fires as a "warning"
    And the rule message includes "Unsubscribed Investor"

  Scenario: Capital call where every investor has a notification subscriber does not fire the warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an investor with a subscribed notification user
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" does not fire

  # Every send path skips a commitment flagged skip_doc_gen, so a missing subscription there is
  # not actionable and must not be reported.
  Scenario: Capital call ignores unsubscribed investors whose commitment skips doc generation
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an unsubscribed investor whose commitment skips doc generation
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" does not fire

  # The warning must agree with who a Capital Call email would actually reach
  # (Investor#notification_users): approved contacts, subscribed to the CapitalCall topic, who
  # pass the fund's access check. Each scenario below breaks exactly one of those.
  Scenario: A contact subscribed only to another topic does not count as a Capital Call subscriber
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an investor "KYC Only Investor" whose only contact is subscribed to "KYC" only
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" fires as a "warning"
    And the rule message includes "KYC Only Investor"

  Scenario: A subscribed contact whose investor has no access to the fund does not count
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an investor "No Access Investor" whose only contact has no access to the fund
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" fires as a "warning"
    And the rule message includes "No Access Investor"

  Scenario: A subscribed contact without the Funds feature does not count
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an investor "No Funds Investor" whose only contact cannot use funds
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" fires as a "warning"
    And the rule message includes "No Funds Investor"

  Scenario: One contact who receives Capital Call emails is enough, even after one who does not
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an investor "Mixed Contacts Investor" whose first contact cannot use funds but whose second contact is subscribed
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" does not fire

  # E5 — Edge case: the subscribers list keeps its name order and cap after sharing the helper
  Scenario: Only the investors with nobody subscribed are named, in name order
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And the entity has opted in to all validation rules
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance for an unsubscribed investor "Zeta Holdings"
    And the capital call has a remittance for a subscribed investor "Gamma Partners"
    And the capital call has a remittance for an investor "Alpha Trust" whose only contact has no access to the fund
    When the validation rules are evaluated for the capital call
    Then the rule "capital_call_investors_without_notification_subscribers" fires as a "warning"
    And the rule message includes "Alpha Trust, Zeta Holdings"
    And the rule "capital_call_investors_without_notification_subscribers" message does not include "Gamma Partners"

  # ── CapitalCommitment rules ────────────────────────────────────────────────────

  # The commitment-time half of the Question 6 proactive check: the same "nobody subscribed"
  # definition as the CapitalCall rule, evaluated when an investor is added to a fund.
  Scenario: Commitment for an investor with no notification subscribers fires a warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital commitment for an investor with no notification subscribers
    When the validation rules are evaluated for the capital commitment
    Then the rule "capital_commitment_investor_without_notification_subscribers" fires as a "warning"
    And the rule message includes "Unsubscribed Investor"

  Scenario: Commitment for an investor with a subscribed notification user does not fire the warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital commitment for an investor with a subscribed notification user
    When the validation rules are evaluated for the capital commitment
    Then the rule "capital_commitment_investor_without_notification_subscribers" does not fire

  Scenario: Commitment that skips doc generation does not fire the warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital commitment that skips doc generation for an investor with no notification subscribers
    When the validation rules are evaluated for the capital commitment
    Then the rule "capital_commitment_investor_without_notification_subscribers" does not fire

  Scenario: Commitment subscription warning can be switched off per entity
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a validation rule override for "capital_commitment_investor_without_notification_subscribers" with "enabled=false"
    And there is a capital commitment for an investor with no notification subscribers
    When the validation rules are evaluated for the capital commitment
    Then the rule "capital_commitment_investor_without_notification_subscribers" does not fire

  # ── CapitalRemittance rules ───────────────────────────────────────────────────

  Scenario: Remittance with no generated notice fires a warning
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital call "{'First Close':'100'}" for the fund
    And there is a capital remittance without a generated notice for the capital call
    When the validation rules are evaluated for the capital remittance
    Then the rule "capital_remittance_notice_not_generated" fires as a "warning"
    And the rule "capital_remittance_notice_not_approved" does not fire

  Scenario: Remittance with an unapproved generated notice fires a blocker
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital call "{'First Close':'100'}" for the fund
    And there is a capital remittance with an unapproved generated notice for the capital call
    When the validation rules are evaluated for the capital remittance
    Then the rule "capital_remittance_notice_not_approved" fires as a "blocker"
    And the rule message includes "1 generated call notice"
    And the rule "capital_remittance_notice_not_generated" does not fire

  Scenario: Remittance with an approved generated notice fires neither rule
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital call "{'First Close':'100'}" for the fund
    And there is a capital remittance with an approved generated notice for the capital call
    When the validation rules are evaluated for the capital remittance
    Then the rule "capital_remittance_notice_not_generated" does not fire
    And the rule "capital_remittance_notice_not_approved" does not fire

  Scenario: Remittance rules are scoped to the individual remittance not the whole call
    Given there is a fund "name=RuleTestFund;currency=INR" for the entity
    And there is a capital call "{'First Close':'100'}" for the fund
    And the capital call has a remittance without a generated notice
    And there is a capital remittance with an approved generated notice for the capital call
    When the validation rules are evaluated for the capital remittance
    Then the rule "capital_remittance_notice_not_generated" does not fire
    And the rule "capital_remittance_notice_not_approved" does not fire

  # ── Override management ──────────────────────────────────────────────────────

  @javascript
  Scenario: Company admin views all rules on the overrides index page
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    When I visit the validation rule overrides page
    Then I see the rule "Valuation Date Not Quarter End" listed
    And I see the rule "Allocation Run Already Locked" listed
    And I see the rule "Fund Ratio Date Not Quarter End" listed

  @javascript
  Scenario: Company admin disables a rule via override
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    When I visit the validation rule overrides page
    And I click "Set Override" for the rule "Valuation Date Not Quarter End"
    And I disable the rule enable toggle
    And I click "Save Override"
    Then I see "Override saved"
    And the rule "valuation_date_not_quarter_end" is disabled for the entity

  @javascript
  Scenario: Company admin tightens a threshold via param override
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    When I visit the validation rule overrides page
    And I click "Set Override" for the rule "Valuation Large Increase"
    And I fill in the param "pct_threshold" with "20"
    And I click "Save Override"
    Then I see "Override saved"

  @javascript
  Scenario: Company admin escalates a warning to a blocker via severity override
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    When I visit the validation rule overrides page
    And I click "Set Override" for the rule "Valuation Date Not Quarter End"
    And I select "Blocker — must fix before saving" from the severity dropdown
    And I click "Save Override"
    Then I see "Override saved"
    And the rule "valuation_date_not_quarter_end" has severity override "blocker" for the entity

  @javascript
  Scenario: Company admin sets a custom message via override
    Given Im logged in as a user "first_name=Test" for an entity "name=RuleTestFirm;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the default validation rules are seeded
    When I visit the validation rule overrides page
    And I click "Set Override" for the rule "Valuation Date Not Quarter End"
    And I fill in the message override with "All valuations must be quarter-end per our policy."
    And I click "Save Override"
    Then I see "Override saved"

  # ── Override effects on evaluation ──────────────────────────────────────────

  Scenario: Disabled rule does not fire even when the condition is violated
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And the entity has opted in to all validation rules
    And there is a validation rule override for "valuation_date_not_quarter_end" with "enabled=false"
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-05-15;per_share_value_cents=100000"
    Then the rule "valuation_date_not_quarter_end" does not fire

  Scenario: Entity that has opted out of all validation rules fires no rules
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And the entity has opted in to all validation rules
    And the entity has opted out of all validation rules
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-05-15;per_share_value_cents=100000"
    Then the rule "valuation_date_not_quarter_end" does not fire

  Scenario: Tighter threshold override is used during evaluation
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a valuation "valuation_date=2026-03-31;per_share_value_cents=100000" for the portfolio company
    And there is a validation rule override for "valuation_large_increase" with "param_overrides=pct_threshold:20"
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-06-30;per_share_value_cents=130000"
    Then the rule "valuation_large_increase" fires as a "warning"

  Scenario: Severity override escalates warning to blocker
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a validation rule override for "valuation_date_not_quarter_end" with "severity_override=blocker"
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-05-15;per_share_value_cents=100000"
    Then the rule "valuation_date_not_quarter_end" fires as a "blocker"

  Scenario: Custom message override is shown in the evaluation result
    Given there is an existing portfolio company ""
    And there is an investment instrument for the portfolio company "name=Stock;category=Unlisted;sub_category=Equity;sector=Tech"
    And there is a validation rule override for "valuation_date_not_quarter_end" with "message_override=Our policy requires quarter-end dates."
    When the validation rules are evaluated for a Valuation with "valuation_date=2026-05-15;per_share_value_cents=100000"
    Then the rule message includes "Our policy requires quarter-end dates."
