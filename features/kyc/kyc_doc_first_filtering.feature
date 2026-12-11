@kyc
Feature: Doc-First Upload Page Filtering
  As a fund admin I want the doc-first upload page to show only documents that have
  extraction rules configured in the KYC Doc Extractor agent, so the investor is not
  overwhelmed by irrelevant upload fields

  Background:
    Given Im logged in as a user "" for an entity "name=DocFilterFund;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is an existing investor "investor_name=DocFilterInvestor" with "1" users
    And the entity has kyc_doc_first_wizard enabled
    And there is a KYC form type "IndividualKyc" for the entity with file custom fields:
      | label                       | condition_on       | condition_params |
      | PAN Card                    |                    |                  |
      | CML                         |                    |                  |
      | Board of Resolution         | power_of_attorney  | Yes              |
      | Any other supporting document |                  |                  |

  # ── H1: Only agent-configured documents appear ─────────────────────────
  @doc_first_filter @rack_test
  Scenario: Doc-first page shows only documents with active extraction rules
    Given there is a KycDocExtractorAgent with rules for "PAN Card" and "CML" for the entity
    When I visit the new investor KYC page
    Then I should see "PAN Card" in the additional documents section
    And I should see "CML" in the additional documents section
    And I should not see "Board of Resolution" in the additional documents section
    And I should not see "Any other supporting document" in the additional documents section

  # ── H2: Freshness-only rules also cause the document to appear ─────────
  @doc_first_filter @rack_test
  Scenario: Doc-first page shows documents with freshness-only rules
    Given there is a KycDocExtractorAgent with rules for "PAN Card" and freshness-only for "Board of Resolution" for the entity
    When I visit the new investor KYC page
    Then I should see "PAN Card" in the additional documents section
    And I should see "Board of Resolution" in the additional documents section
    And I should not see "CML" in the additional documents section

  # ── H3: Documents with no rules are excluded ──────────────────────────
  @doc_first_filter @rack_test
  Scenario: Documents that appear in agent sidebar but have zero rules are excluded
    Given there is a KycDocExtractorAgent with rules for "PAN Card" and an empty entry for "Any other supporting document" for the entity
    When I visit the new investor KYC page
    Then I should see "PAN Card" in the additional documents section
    And I should not see "Any other supporting document" in the additional documents section

  # ── H4: Context text explains purpose of uploads ───────────────────────
  @doc_first_filter @rack_test
  Scenario: Additional documents section shows context text about AI extraction
    Given there is a KycDocExtractorAgent with rules for "PAN Card" and "CML" for the entity
    When I visit the new investor KYC page
    Then I should see "These documents will be used for AI extraction and verification"
    And I should see "Any other required documents can be uploaded while reviewing the form"

  # ── H5: Help text from FormCustomField is displayed ────────────────────
  @doc_first_filter @rack_test
  Scenario: Custom help text set on a FormCustomField is shown below the upload
    Given there is a KycDocExtractorAgent with rules for "PAN Card" and freshness-only for "Board of Resolution" for the entity
    And the "Board of Resolution" custom field has help_text "Required only if POA is Yes. Upload and re-extract to check freshness."
    When I visit the new investor KYC page
    Then I should see "Required only if POA is Yes. Upload and re-extract to check freshness."

  # ── E1: No agent configured — all file fields shown (fallback) ────────
  @doc_first_filter @rack_test
  Scenario: When no KYC Doc Extractor agent exists all File fields are shown
    When I visit the new investor KYC page
    Then I should see "PAN Card" in the additional documents section
    And I should see "CML" in the additional documents section
    And I should see "Board of Resolution" in the additional documents section
    And I should see "Any other supporting document" in the additional documents section

  # ── E2: Conditional field appears if agent has rule for it ─────────────
  @doc_first_filter @rack_test
  Scenario: A conditional File field shows on doc-first when agent has a rule for it
    Given there is a KycDocExtractorAgent with freshness-only for "Board of Resolution" for the entity
    When I visit the new investor KYC page
    Then I should see "Board of Resolution" in the additional documents section
