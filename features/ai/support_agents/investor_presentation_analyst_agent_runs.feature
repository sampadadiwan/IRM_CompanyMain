@ai
Feature: Investor Presentation Analyst Agent — re-runs, guards and batch runs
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

  # ── Digest caching — questions reused when flags unchanged ───────────────────

  Scenario: Questions are reused when cross-period flags have not changed
    # Run the agent twice on the same presentations with no data changes.
    # The second run should detect the same flags_digest and reuse the cached questions
    # rather than making a new LLM call for question generation.
    # LLM responses are stubbed deterministically here — this scenario tests the
    # caching logic itself, not live-LLM output, which can legitimately vary in
    # wording between identical calls and would make an exact digest match flaky.
    Given the LLM gives deterministic responses for digest caching
    And Acme Analytics has a Q1 2025 investor presentation attached to a KPI report
    And Acme Analytics has a Q4 2025 investor presentation showing a missed ARR target
    When I run the investor presentation analyst agent for Acme Analytics
    Then the analyst report should store a flags_digest
    And I record the first run questions and flags_digest
    When I run the investor presentation analyst agent for Acme Analytics a second time
    Then the analyst report final_status should be "ready"
    And the analyst report should have the same flags_digest as the first run
    And the analyst report should have the same analyst questions as the first run

  # ── Initialization guards ─────────────────────────────────────────────────────

  Scenario: Non-portfolio-company target — agent skips immediately
    # initialize_agent returns false if target.category != "Portfolio Company".
    # No SupportAgentReport should be created for an LP investor.
    Given there is an existing investor "investor_name=Silent LP"
    When I run the investor presentation analyst agent for "Silent LP"
    Then no analyst report should be created for "Silent LP"

  Scenario: Disabled agent — skips all processing
    Given the investor presentation analyst agent is disabled
    And Acme Analytics has a Q4 2025 investor presentation showing a missed ARR target
    When I run the investor presentation analyst agent for Acme Analytics
    Then no analyst report should be created for Acme Analytics

  # ── Batch run ─────────────────────────────────────────────────────────────────

  @llm
  Scenario: Batch run processes multiple portfolio companies sequentially
    # process_batch mirrors PortfolioScoringAgent: sequential, soft-fail per company.
    # Both companies have one presentation each → single-period runs.
    Given there is also a portfolio company for batch run "name=Beta Corp;category=Portfolio Company"
    And each company has one investor presentation
    When I run the investor presentation analyst agent in batch mode for both companies
    Then the batch result should show 2 successes and 0 errors
    And an analyst report should exist for Acme Analytics
    And an analyst report should exist for Beta Corp
