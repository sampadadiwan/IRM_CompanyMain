# Cancel from the progress panel must stop the run. The job kept its own in-memory copy of the report
# and saved it after every step, so the cancel (written to the DB) was overwritten and the run went on
# to "ready". Every step save now re-reads the cancel flag from the database first.
#
# Jobs run inline in tests, so a real click cannot land part-way through a run: the cancel is written
# from inside the KPI step, the same way support_agents#cancel writes it.
@ai
Feature: Cancelling a running agent stops it

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a support agent "agent_type=PortfolioCompanyAgent;name=PortCo Analyst;enabled=true"
    And there is an existing portfolio company "name=TechCorp;category=Portfolio Company"
    And the LLM is stubbed for the agent run

  # E — Edge case: the user cancels while the run is on its KPI check
  Scenario: A run cancelled part-way stops there and stays cancelled
    Given the user will cancel the run while it checks KPIs
    When the agent runs for the portfolio company "TechCorp" with the step view
    Then the agent's report for "TechCorp" should stay "cancelled"
    And the report step "check_valuations" for "TechCorp" should still be "pending"
    And the agent's latest execution log should be "failed" with "Cancelled by user"

  # H — Happy path: the same run, not cancelled, finishes every step
  Scenario: A run nobody cancels finishes every step
    When the agent runs for the portfolio company "TechCorp" with the step view
    Then the agent's report for "TechCorp" should not be "cancelled"
    And the agent's latest execution log should be "completed" with ""
