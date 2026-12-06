# add-support-assistant — the code copy (card ⑥): built per revision without security or sign-in code,
# scanned for secrets before it is used, three revisions kept.
# Worked examples: openspec/changes/add-support-assistant/business-rules.md (H13, H14, E20–E22, X25, X26)
@support_assistant
Feature: Support Assistant code copy

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H13, X26 — Happy path: the copy is current, has its symbol index, and holds no security or sign-in code
  Scenario: Build
    Then the code copy "test0001" is current
    And the copy "test0001" holds "symbols.json"
    And the copy "test0001" holds "app/packs/funds/models/capital_commitment.rb"
    And the copy "test0001" does not hold "app/packs/funds/policies/capital_commitment_policy.rb"
    And the copy "test0001" does not hold "config/initializers/devise.rb"
    And the copy "test0001" does not hold "app/packs/core/services/two_factor_verifier.rb"

  # E21 — Edge case: building the same revision again changes nothing
  Scenario: Same revision again
    When the code copy "test0001" is built
    Then the build says "unchanged"
    And the code copy "test0001" is current

  # E20 — Edge case: three copies are kept
  Scenario: Keep three
    When the code copy "test0002" is built
    And the code copy "test0003" is built
    And the code copy "test0004" is built
    Then the code copy "test0004" is current
    And the copies kept are "test0002, test0003, test0004"

  # X25 — Error case: a secret stops the copy; the old one stays current and super users are alerted
  Scenario: Secret committed
    Given a CapHive super user "Priya Nair"
    When the code copy "test0002" is built with a secret in "lib/fixture_report.rake"
    Then the build says "scan_failed"
    And the code copy "test0001" is current
    And CapHive super users are alerted "Support Assistant code copy for test0002 not published: secret found in lib/fixture_report.rake"

  # E22 — Edge case: every security-named file in the real tree is left out or reviewed as harmless
  Scenario: Security-named files are reviewed
    Then every security-named file in the app is left out of the copy or listed as not security code

  # H14 — Happy path: the Support Console's copy keeps its own rules (policies and sign-in code stay in it)
  Scenario: Support Console copy unchanged
    Then the Support Console's exclusions leave policies in its copy

  # X53 — Error case: this repository's own committed code builds a copy that passes the secret scan
  # (otherwise every deploy would keep the previous copy) and holds no security or sign-in code
  Scenario: The real code builds clean
    Then a copy of this repository's committed code passes the secret scan without security code
