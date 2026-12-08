@integrations
Feature: Integrations page — built-in data feeds
  The market data feeds a firm runs are listed read-only on the Integrations page with their latest
  run; firms that use market data without Integrations still see this section.
  Worked examples: openspec/changes/integration-connections/business-rules.md § 6

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has "enable_market_rates" switched on
    And the entity has "enable_market_prices" switched on
    And Market Data settings select FX provider "ecb" and price providers "nse, amfi"
    And the "ecb" "fx" feed ran on "2026-11-19" with status "ok", 14 loaded and 0 missing
    And the "nse" "prices" feed ran on "2026-11-19" with status "partial", 10 loaded and 2 missing
    And the "nse" "corp_actions" feed ran on "2026-11-19" with status "ok", 0 loaded and 0 missing

  # H19 — Happy path: each feed in use with its latest status and a Settings link
  @integration_stubs @rack_test
  Scenario: H19 Feeds listed with status
    Given the entity has integrations switched on
    When I open the Integrations page
    Then the feed "ECB · FX rates" shows "Healthy"
    And the feed "ECB · FX rates" shows "14 loaded"
    And the feed "NSE · Prices" shows "Partial"
    And the feed "NSE · Prices" shows "2 missing"
    And the feed "AMFI · Prices" shows "Not run yet"
    And the feed "NSE · Corporate actions" shows "Healthy"
    And the feed "ECB · FX rates" shows "Settings"

  # E39 — Edge case: only the feeds the firm selected (no BSE, no F&O with derivatives off)
  @integration_stubs @rack_test
  Scenario: E39 Only feeds in use
    Given the entity has integrations switched on
    When I open the Integrations page
    Then there is no feed "BSE · Prices"
    And there is no feed "NSE · F&O"

  # E40 — Edge case: a selected feed with no runs
  @integration_stubs @rack_test
  Scenario: E40 Not run yet
    Given the entity has integrations switched on
    When I open the Integrations page
    Then the feed "AMFI · Prices" shows "Not run yet"

  # E41 — Edge case: market data without Integrations shows only the feeds
  @integration_stubs @rack_test
  Scenario: E41 Market-data-only firm
    When I open the Integrations page
    Then the feed "ECB · FX rates" shows "Healthy"
    And the page shows no systems or connections
    When I post to "/integrations/slack/connect"
    Then my entity has 0 Slack connections

  # E42 — Edge case: a partial feed counts towards "need attention"
  @integration_stubs @rack_test
  Scenario: E42 Need attention includes feeds
    Given the entity has integrations switched on
    And my entity has a Slack connection to "#fund-ops"
    When I open the Integrations page
    Then the need-attention count is 1

  # E51 — Edge case: a market data feature that's on with no feed selected still shows, as off
  @integration_stubs @rack_test
  Scenario: E51 Feature on, feed not switched on
    Given the entity has integrations switched on
    And the entity has "enable_market_prices" switched on
    And Market Data settings select FX provider "" and price providers ""
    When I open the Integrations page
    Then the feed "FX rates" shows "Not switched on"
    And the feed "Prices" shows "Not switched on"

  # E43 — Edge case: a failed run shows plain words, never the stored error
  @integration_stubs @rack_test
  Scenario: E43 Failed run hides raw error
    Given the entity has integrations switched on
    And the "ecb" "fx" feed ran on "2026-11-20" with status "failed", 0 loaded and 3 missing
    When I open the Integrations page
    Then the feed "ECB · FX rates" shows "Failed"
    And the feed "ECB · FX rates" shows "provider unavailable"
    And the page does not show "secret-path"
