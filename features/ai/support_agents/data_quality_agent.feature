# The Data Quality agent's findings used to reach only its email. The saved report stored none of them
# (the report keeps only issues with a message, and these had none), no health score, and a scheduled
# run ended on the failure track. Each finding now carries a message, and the score and per-check
# results are saved on the report.
@ai
Feature: Data Quality agent saves what it finds

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And there is a fund "name=Quality Fund" for the entity
    And there is an existing investor "investor_name=Overflow LP"
    And there is an investor_kyc for the investor
    And there is a capital commitment for the investor
    And a data quality agent runs every check without emailing

  # E — Edge case: an LP has paid in more than it committed; the run's report names it
  Scenario: A commitment overflow is saved on the report with the health score
    Given the commitment has collected more than it committed
    When the data quality agent runs for the fund on a schedule
    Then the data quality run should succeed
    And the data quality report should list a commitment issue mentioning "Overflow LP"
    And the data quality report should hold a health score of 67
    And the data quality report should hold the result of 3 checks

  # H — Happy path: nothing wrong — the run succeeds with a full score and no findings
  Scenario: A clean fund is saved with a full score
    When the data quality agent runs for the fund on a schedule
    Then the data quality run should succeed
    And the data quality report should hold a health score of 100
    And the data quality report should list no commitment issues
