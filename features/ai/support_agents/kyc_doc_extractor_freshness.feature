Feature: KYC Doc Extractor Document Freshness Check
  As a fund operations admin
  I want the doc extractor agent to check whether uploaded documents are within their age limit
  So that stale documents are flagged during the extraction process

  # Freshness check is an optional post-extraction step. When check_freshness is true and
  # max_age_months is configured on a rule, the agent asks the LLM to extract the document
  # date, then compares: document_date >= (Time.zone.today - max_age_months.months).
  # If the date cannot be determined, falls back to the document upload date.

  Background:
    Given there is a user "" for an entity "entity_type=Investment Fund"
    And there is an existing investor "investor_name=Test Investor"
    And the entity has an active employee
    And there is an InvestorKyc record for the investor
    And the KYC doc extractor agent is enabled for the entity

  # ── H1: Fresh document passes ───────────────────────────────────────────
  Scenario: Document within age limit gets fresh status
    Given the extractor has a rule for "Board Resolution" extracting "board_res_date" with freshness check max 6 months
    And the KYC has an uploaded document labeled "Board Resolution"
    And the LLM will extract "ABCDE1234F" for "board_res_date" from "Board Resolution"
    And the LLM will extract the date "2026-10-15" from the "Board Resolution" document
    When I run the KYC doc extractor agent
    Then the extraction results for "board_res_date" should have freshness_status "fresh"

  # ── H2: Stale document is flagged ───────────────────────────────────────
  Scenario: Document exceeding age limit gets stale status
    Given the extractor has a rule for "Board Resolution" extracting "board_res_date" with freshness check max 6 months
    And the KYC has an uploaded document labeled "Board Resolution"
    And the LLM will extract "OLD-VALUE" for "board_res_date" from "Board Resolution"
    And the LLM will extract the date "2026-04-01" from the "Board Resolution" document
    When I run the KYC doc extractor agent
    Then the extraction results for "board_res_date" should have freshness_status "stale"
    And the extraction results for "board_res_date" should have document_age_months greater than 6

  # ── H3: Multiple rules same doc use strictest max_age ───────────────────
  Scenario: Strictest max_age_months is used when multiple rules reference same document
    Given the extractor has a rule for "Board Resolution" extracting "board_res_date" with freshness check max 12 months
    And the extractor has a rule for "Board Resolution" extracting "board_res_number" with freshness check max 6 months
    And the KYC has an uploaded document labeled "Board Resolution"
    And the LLM will extract "2026-01-01" for "board_res_date" from "Board Resolution"
    And the LLM will extract "BR-2026-001" for "board_res_number" from "Board Resolution"
    And the LLM will extract the date "2026-08-01" from the "Board Resolution" document
    When I run the KYC doc extractor agent
    Then the freshness check should use max age 6 months for "Board Resolution"

  # ── E1: LLM returns UNKNOWN → falls back to upload date ────────────────
  Scenario: Unreadable document date falls back to upload date
    Given the extractor has a rule for "Board Resolution" extracting "board_res_date" with freshness check max 6 months
    And the KYC has an uploaded document labeled "Board Resolution" uploaded 2 months ago
    And the LLM will extract "SOME-VALUE" for "board_res_date" from "Board Resolution"
    And the LLM will return "UNKNOWN" when asked for the document date of "Board Resolution"
    When I run the KYC doc extractor agent
    Then the extraction results for "board_res_date" should have freshness_note mentioning "upload date"

  # ── E2: Freshness document not uploaded → unknown status ────────────────
  Scenario: Missing document produces unknown freshness status
    Given the extractor has a rule for "Board Resolution" extracting "board_res_date" with freshness check max 6 months
    And the KYC does not have a document labeled "Board Resolution"
    When I run the KYC doc extractor agent
    Then the agent should skip freshness check for "Board Resolution"

  # ── E3: LLM error during freshness → unknown status ────────────────────
  Scenario: LLM error during freshness check produces unknown status
    Given the extractor has a rule for "Board Resolution" extracting "board_res_date" with freshness check max 6 months
    And the KYC has an uploaded document labeled "Board Resolution"
    And the LLM will extract "SOME-VALUE" for "board_res_date" from "Board Resolution"
    And the LLM will raise an error when asked for the document date of "Board Resolution"
    When I run the KYC doc extractor agent
    Then the freshness result for "Board Resolution" should have freshness_status "unknown"

  # ── E4: Rule without freshness → no freshness data in results ──────────
  Scenario: Extraction rule without freshness config has no freshness data
    Given the extractor has a rule for "PAN Card" extracting "PAN" without freshness check
    And the KYC has an uploaded document labeled "PAN Card"
    And the LLM will extract "ABCDE1234F" for "PAN" from "PAN Card"
    When I run the KYC doc extractor agent
    Then the extraction results for "PAN" should not have freshness_status
