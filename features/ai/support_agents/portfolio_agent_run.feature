@ai
Feature: Portfolio Agent Run View
  As a fund manager
  I want to run portfolio company agents on selected companies
  So that I can analyze multiple portfolio companies at once

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a support agent "agent_type=PortfolioCompanyAgent;name=PortCo Analyst;enabled=true"
    And there is an existing portfolio company "name=TechCorp;category=Portfolio Company"
    And portfolio company is added to list of companies
    And there is an existing portfolio company "name=HealthInc;category=Portfolio Company"
    And portfolio company is added to list of companies
    And there is an existing portfolio company "name=ConsumerBrand;category=Portfolio Company"
    And portfolio company is added to list of companies
    And the portfolio companies are tagged randomly from "Fintech, SaaS, Healthcare, D2C"
    And the portfolio companies belong to sectors "FinTech, HealthTech, E-commerce"

  Scenario: View portfolio agent run page with filters
    When I visit the portfolio agent run page
    Then I should see the page title "Portfolio Agent Run"
    And I should see the filter section for tags and sectors
    And I should see the company selection dropdown
    And I should see the run agent button
    And I should see a table of portfolio companies

  Scenario: Filter portfolio companies by tags
    Given the portfolio companies are tagged with "Fintech"
    When I visit the portfolio agent run page
    And I select tag "Fintech" from the filter
    And I click the search button
    Then I should only see portfolio companies with tag "Fintech"

  Scenario: Filter portfolio companies by specific company selection
    When I visit the portfolio agent run page
    And I select 2 companies from the dropdown
    And I click the search button
    Then I should see exactly 2 companies in the table

  Scenario: Display last run times for companies
    Given the agent has run for "TechCorp" 2 hours ago
    When I visit the portfolio agent run page
    Then I should see "2 hours ago" in the "Last Run" column for "TechCorp"


  Scenario: Display agent report status with issue counts
    Given the agent report for "TechCorp" has 3 KPI blocking issues
    And the agent report for "TechCorp" has 2 valuation blocking issues
    And the agent report for "TechCorp" has 1 missing document
    When I visit the portfolio agent run page
    Then I should see "3 KPI reports missing" button in danger state for "TechCorp"
    And I should see "2 valuations missing" button in danger state for "TechCorp"
    And I should see "1 doc missing" button in danger state for "TechCorp"

  # E — Edge case: another agent (Note Summarizer) stored a report against the company first. The
  # row must show the Portfolio Company agent's own report, not whichever report the database
  # returns first (it used to show the note report's "0 KPI", now "KPIs in").
  Scenario: The row shows this agent's report when another agent also reported on the company
    Given another agent already stored a report for "TechCorp"
    And the agent report for "TechCorp" has 3 KPI blocking issues
    When I visit the portfolio agent run page
    Then I should see "3 KPI reports missing" button in danger state for "TechCorp"

  # E — Edge case: Run Now finds every company missing its KPIs and valuations. The run completes,
  # but the history says how many companies need attention instead of a plain "3 processed".
  Scenario: Run Now records the companies that need attention in the execution history
    Given the portfolio company agent is enabled for the entity
    And the LLM is stubbed for the agent run
    When I run the agent now from its page
    And I open the agent's Execution History tab
    Then the latest run should show 3 processed and 3 needing attention

  # H — Happy path: opening a run in the Execution History shows what it found, not only counts — a help
  # box saying what the output is and what to do, then the agent's own Portfolio Agent Reports table
  # limited to the companies this run checked.
  Scenario: Opening a run in the Execution History shows each company's result and explains it
    Given the portfolio company agent is enabled for the entity
    And the LLM is stubbed for the agent run
    When I run the agent now from its page
    And I open the agent's Execution History tab
    And I open the latest run
    Then the run explains "Compliance of each portfolio company"
    And the run shows the "Portfolio Agent Reports" tab with "TechCorp, HealthInc, ConsumerBrand"

  # E — Edge case: the firm's agent is not id 2. The button used to post to agent 2 whatever the firm,
  # so it ran another firm's agent (refused) or none. It now runs this firm's own agent, through the
  # batch path, and the history counts the companies left blocked.
  Scenario: Run Agent on Selected Companies runs this firm's own agent
    Given the portfolio company agent is enabled for the entity
    And the firm's portfolio company agent is not the one with id 2
    And the LLM is stubbed for the agent run
    When I visit the portfolio agent run page
    And I run the agent on the selected companies
    And I open the agent's Execution History tab
    Then the latest run should show 3 processed and 3 needing attention

  # E — Edge case: a firm with no Portfolio Company agent gets a disabled button that says why
  Scenario: Without a Portfolio Company agent the run button is disabled and says why
    Given the firm has no portfolio company agent
    When I visit the portfolio agent run page
    Then the run agent button should be disabled with "Set up the Portfolio Company agent first"

  Scenario: Display agent report with no issues
    Given the agent report for "HealthInc" has no issues
    When I visit the portfolio agent run page
    Then I should see "KPIs in" button in success state for "HealthInc"
    And I should see "Valuation in" button in success state for "HealthInc"
    And I should see "Docs in" button in success state for "HealthInc"

  Scenario: Table displays company information
    When I visit the portfolio agent run page
    Then I should see "TechCorp" in the company name column
    And I should see a link to the company page
