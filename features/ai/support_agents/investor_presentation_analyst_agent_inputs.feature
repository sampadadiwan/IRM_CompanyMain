@ai
Feature: Investor Presentation Analyst Agent — which documents it reads
  As a fund manager
  I want the agent to read investor presentations across periods
  So that I get a pre-board briefing, cross-period flags, and a Management Accountability Score
  without manually re-reading every deck before every board call

  # The agent pipeline (7 Trailblazer steps):
  #   initialize_agent → collect_presentations → extract_intelligence →
  #   compare_across_periods → generate_analyst_qs → compute_scores → store_results
  #
  # These are integration tests — the real LlmService.ruby_llm_chat is called.
  # Presentation text is real .txt content written to Tempfiles and attached via Shrine.
  # Assertions are structural (presence, type, count) rather than exact LLM values.
  #
  # Tag @llm marks scenarios that make live API calls (gemini-3-flash).
  #
  # PRD: docs/modules/ai/investor_presentation_analyst_prd.md

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing portfolio company "name=Acme Analytics;category=Portfolio Company"
    And the investor presentation analyst agent is configured for the entity

  # ── No matching documents ─────────────────────────────────────────────────────

  Scenario: No presentation documents found — report is blocked
    # The agent looks for documents whose names match the presentation_doc_names CSV.
    # A "Financial Model" doc does not match any default name → collection blocked.
    Given Acme Analytics has a KPI report with a document named "Financial Model"
    When I run the investor presentation analyst agent for Acme Analytics
    Then the analyst report final_status should be "blocked"
    And the analyst report should have 0 period_records
    And the analyst report collection_issues should mention "No presentation documents found"

  # E — Edge case: the deck is there but nothing can be read from it (blank, or the file is gone). Nothing
  # was extracted, so there is no score — and no "Not enough history" reason either, which used to show
  # a run that read nothing as a neutral "Not Enough History". The blocking issue says what happened.
  Scenario: A deck that cannot be read gives no score and says nothing was extracted
    Given Acme Analytics has an investor presentation that cannot be read
    When I run the investor presentation analyst agent for Acme Analytics
    Then the analyst report should have 0 period_records
    And the analyst report should have no score and no reason for skipping one
    And the analyst report analysis_issues should mention "No records extracted"

  # ── Custom document name filter ───────────────────────────────────────────────

  @llm
  Scenario: Custom presentation_doc_names CSV overrides the default name list
    # When the GP configures "Board Update, Q-Report" the agent ignores default names
    # and only matches documents whose name contains "Board Update" or "Q-Report".
    Given the agent is configured with presentation_doc_names "Board Update, Q-Report"
    And Acme Analytics has a KPI report with a document named "Board Update Q4 2025" matching the custom filter
    When I run the investor presentation analyst agent for Acme Analytics
    Then the analyst report final_status should be "ready"
    And the analyst report should have 1 period_record
