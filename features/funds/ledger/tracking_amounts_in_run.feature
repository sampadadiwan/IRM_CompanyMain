@funds
Feature: Tracking amounts are right while an allocation run is on
  A fund kept in INR can also be tracked in USD. With ALLOCATION_TRACKING_IN_RUN on, a run works out each entry's
  tracking amount as it saves it, so formulas that add up tracking amounts in the same run read correct figures.
  Only when tracking currency is turned on for the entity and the fund.
  Worked examples: docs/modules/allocation/tracking_amounts_in_run_design.md

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And the entity has "enable_tracking_currency" permission
    And there is a fund "name=Tracking Fund;currency=INR;tracking_currency=USD;unit_types=A" for the entity
    And the allocation coverage ledger is empty
    And the allocation coverage fund has folio "A" in "INR" committing "1000000"
    And the allocation coverage fund has folio "B" in "INR" committing "1000000"

  # H1 — Happy path: a formula later in the same run adds up tracking amounts that are already there
  # H2 — Happy path: a split entry gets its own share's tracking amount, not the whole fund's
  # E1 — Edge case: a zero share tracks 0, whatever the fund entry's tracking amount
  # E2 — Edge case: a Percentage entry is 1:1
  # E3 — Edge case: the Quarterly / YTD / Since Inception rows are converted from their own amounts
  # E4 — Edge case: each entry uses the rate for its own date
  # E6 — Edge case: a rate added after the run does not change what the run saved
  # E7 — Edge case: an uploaded entry keeps the tracking amount it was uploaded with
  @allocation_coverage @tracking_in_run
  Scenario: H1 H2 E1 E2 E3 E4 E6 E7 A run saves each entry with its own tracking amount
    Given tracking amounts in allocation runs are "on"
    And 1 INR is "0.0125" USD from day -60 of the period
    And 1 INR is "0.0200" USD from day 20 of the period
    And an uploaded fund-level "Audit Fees" of "100000" tracked at "1300" in the period
    And an uploaded fund-level "Zero Fees" of "0" tracked at "999" in the period
    And the tracking fund splits "Audit Fees" equally with period totals
    And the tracking fund splits "Zero Fees" equally
    And the tracking fund has a formula "Ownership Percentage" of:
      """
      1250
      """
    And the tracking fund has a formula "Audit Fees tracking" of:
      """
      capital_commitment.account_entries.where(name: "Audit Fees").not_cumulative.where(reporting_date: @start_date..@end_date).sum(:tracking_amount_cents)
      """
    When I allocate this quarter from the Allocate screen
    Then the allocation coverage run succeeded
    And folio "A" shows "Audit Fees" of "50000" tracked at "625"
    And folio "B" shows "Audit Fees" of "50000" tracked at "625"
    And folio "A" shows "Since Inception Audit Fees" of "50000" tracked at "625"
    And folio "A" shows "Zero Fees" of "0" tracked at "0"
    And folio "A" has "Ownership Percentage" stored with tracking amount "12.5"
    And folio "A" shows "Audit Fees tracking" of "625" tracked at "12.5"
    And the fund-level total of "Audit Fees tracking" is "1250" tracked at "25"
    And the uploaded "Audit Fees" is still tracked at "1300"
    Given 1 INR is "0.0300" USD from day 5 of the period
    When the nightly tracking currency job runs for the fund
    Then folio "A" shows "Audit Fees" of "50000" tracked at "625"

  # H3 — Happy path: a feeder's copy of a master fund entry is converted from the feeder's own amount
  @allocation_coverage @tracking_in_run
  Scenario: H3 A feeder's entry is tracked from its own amount, not the master fund's
    Given tracking amounts in allocation runs are "on"
    And 1 INR is "0.0125" USD from day -60 of the period
    And the tracking fund's master fund has "Audit Fees" of "100000" tracked at "1300" in the period
    And the tracking fund takes a tenth of the master fund's "Audit Fees"
    When I allocate this quarter from the Allocate screen
    Then the allocation coverage run succeeded
    And folio "A" shows "Audit Fees" of "10000" tracked at "125"

  # X2 — Error case: flag off, exactly as before
  # E5 — Edge case: tracking currency not turned on for the entity, or none on the fund: exactly as before
  @allocation_coverage @tracking_in_run
  Scenario Outline: X2 E5 Nothing changes unless the flag and tracking currency are both on (<case>)
    Given tracking amounts in allocation runs are "<flag>"
    And 1 INR is "0.0125" USD from day -60 of the period
    And tracking currency is "<entity>" for the entity and "<currency>" for the fund
    And an uploaded fund-level "Audit Fees" of "100000" tracked at "1300" in the period
    And the tracking fund splits "Audit Fees" equally
    When I allocate this quarter from the Allocate screen
    Then the allocation coverage run succeeded
    And folio "A" has "Audit Fees" stored with tracking amount "1300"

    Examples:
      | case              | flag | entity | currency |
      | flag off          | off  | on     | USD      |
      | entity off        | on   | off    | USD      |
      | no fund currency  | on   | on     |          |
      | the same currency | on   | on     | INR      |

  # X1 — Error case: no rate: saved as 0, the run succeeds with a warning, the nightly job fills it later
  @allocation_coverage @tracking_in_run
  Scenario: X1 A missing rate does not stop the run
    Given tracking amounts in allocation runs are "on"
    And the entity has no exchange rates
    And an uploaded fund-level "Audit Fees" of "100000" tracked at "1300" in the period
    And the tracking fund splits "Audit Fees" equally
    When I allocate this quarter from the Allocate screen
    Then the allocation coverage run succeeded
    And the run warned once that there was no INR to USD rate
    And folio "A" shows "Audit Fees" of "50000" tracked at "0"
    Given 1 INR is "0.0125" USD from day -60 of the period
    When the nightly tracking currency job runs for the fund
    Then folio "A" shows "Audit Fees" of "50000" tracked at "625"

  # H4 — Happy path: a corrected total grows by this period's entries only
  # H5 — Happy path: re-running the period gives the same total
  @allocation_coverage @tracking_in_run
  Scenario: H4 H5 Tracking totals stop adding their own history again
    Given tracking amounts in allocation runs are "on"
    And 1 INR is "0.0125" USD from day -60 of the period
    And an uploaded fund-level "Audit Fees" of "100000" tracked at "1300" in the period
    And the tracking fund splits "Audit Fees" equally
    And the tracking fund has a formula "Audit Fees tracking" of:
      """
      capital_commitment.account_entries.where(name: "Audit Fees").not_cumulative.where(reporting_date: ..@end_date).sum(:tracking_amount_cents) + capital_commitment.get_account_entry_or_zero(fund_formula.name, @start_date).amount_cents
      """
    And folio "A" was allocated "Audit Fees" tracked at "500" on day -20 and "300" on day -10
    And folio "A" stored "Audit Fees tracking" as "500" on day -20 and "1300" on day -10
    When the tracking totals fix is previewed
    Then folio "A" has "Audit Fees tracking" stored as "500" on day -20 and "1300" on day -10
    When the tracking totals fix is applied
    Then folio "A" has "Audit Fees tracking" stored as "500" on day -20 and "800" on day -10
    And the fund is not on incremental allocation
    When I allocate this quarter from the Allocate screen
    Then folio "A" shows "Audit Fees tracking" of "1425" tracked at "17.8125"
    When I re-run this quarter from the Allocate screen, confirming the replace popup
    Then folio "A" shows "Audit Fees tracking" of "1425" tracked at "17.8125"

  # R1 — Happy path: a stored split with the whole fund's tracking amount is corrected; a second run finds nothing
  # R2 — Edge case: uploaded entries are left alone
  # R3 — Error case: tracking currency not turned on: nothing is changed, by the repair or the totals fix
  # R4 — Error case: the totals fix does not write while the run flag is off
  @allocation_coverage @tracking_in_run
  Scenario: R1 R2 R3 R4 The repair corrects copied tracking amounts and nothing else
    Given tracking amounts in allocation runs are "off"
    And 1 INR is "0.0125" USD from day -60 of the period
    And an uploaded fund-level "Audit Fees" of "100000" tracked at "1300" in the period
    And the tracking fund splits "Audit Fees" equally
    When I allocate this quarter from the Allocate screen
    Then folio "A" has "Audit Fees" stored with tracking amount "1300"
    Given tracking currency is "off" for the entity and "USD" for the fund
    Then the tracking repair, applied, corrects 0 entries
    And the tracking totals fix is refused
    Given tracking currency is "on" for the entity and "USD" for the fund
    Then the tracking totals fix is refused
    And the tracking repair, previewed, reports 2 entries
    And folio "A" has "Audit Fees" stored with tracking amount "1300"
    And the tracking repair, applied, corrects 2 entries
    And folio "A" shows "Audit Fees" of "50000" tracked at "625"
    And the uploaded "Audit Fees" is still tracked at "1300"
    And the tracking repair, applied, corrects 0 entries
