@reports
Feature: ReportBuilderConfig — template parsing and validation

  Scenarios exercise the Config value object in isolation (no DB needed).

  @rack_test
  Scenario: Valid root model produces a valid config
    Given a report builder config with root model "Investor"
    When I check if the config is valid
    Then the config should be valid
    And the root class should be "Investor"

  Scenario: Unknown root model makes the config invalid
    Given a report builder config with root model "NonExistentModelXYZ"
    When I check if the config is valid
    Then the config should not be valid

  Scenario: Blank root model makes the config invalid
    Given a report builder config with root model ""
    When I check if the config is valid
    Then the config should not be valid

  @rack_test
  Scenario: Config parses joins from template JSON
    Given a report builder config with template:
      """
      {
        "root_model": "Investor",
        "joins": [
          { "relation": "capital_commitments", "model": "CapitalCommitment" },
          { "relation": "investor_kycs",        "model": "InvestorKyc" }
        ],
        "aggregates": {},
        "root_filters": {},
        "sort": {}
      }
      """
    Then the config should have 2 joins
    And join_for "capital_commitments" should not be nil
    And join_for "investor_kycs" should not be nil

  @rack_test
  Scenario: aggregate_for resolves with and without col-type suffix
    Given a report builder config with template:
      """
      {
        "root_model": "Investor",
        "joins": [],
        "aggregates": {
          "capital_commitments.folio_committed_amount": "sum"
        },
        "root_filters": {},
        "sort": {}
      }
      """
    Then the aggregate for "capital_commitments.folio_committed_amount" should be "sum"
    And the aggregate for "capital_commitments.folio_committed_amount; num-col" should be "sum"
    And the aggregate for "capital_commitments.other_column" should be nil

  @rack_test
  Scenario: Config handles empty/nil template gracefully
    Given a report builder config with template:
      """
      {}
      """
    When I check if the config is valid
    Then the config should not be valid
    And the config should have 0 joins

  # monetized? walks real AR associations from the root model — it doesn't
  # require the relation to be declared in config.joins (there's no injection
  # surface here; it only drives display formatting, not SQL).
  @rack_test
  Scenario: monetized? is true for a Money attribute reached via a real association
    Given a report builder config with root model "Investor"
    Then column "capital_commitments.folio_committed_amount" should be monetized

  Scenario: monetized? is false for a plain, non-Money column
    Given a report builder config with root model "Investor"
    Then column "capital_commitments.fund_close" should not be monetized

  Scenario: monetized? is false when the relation doesn't exist on the root model
    Given a report builder config with root model "Investor"
    Then column "not_a_real_relation.amount" should not be monetized

  @rack_test
  Scenario: currency_symbol returns the configured currency's symbol
    Given a report builder config with template:
      """
      {
        "root_model": "Investor",
        "joins": [],
        "aggregates": {},
        "root_filters": {},
        "sort": {},
        "currency": "USD"
      }
      """
    Then the currency symbol should be "$"

  @rack_test
  Scenario: currency_symbol is nil when no currency is configured
    Given a report builder config with root model "Investor"
    Then the currency symbol should be nil

  @rack_test
  Scenario: currency_symbol is nil for an invalid currency code
    Given a report builder config with template:
      """
      {
        "root_model": "Investor",
        "joins": [],
        "aggregates": {},
        "root_filters": {},
        "sort": {},
        "currency": "NOT_A_REAL_CURRENCY"
      }
      """
    Then the currency symbol should be nil
