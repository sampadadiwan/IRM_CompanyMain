# The one-off Template Check backfill over every stored Word template
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md#1-upload-and-card--phase-1
Feature: Template Check backfill
  Ops runs template_checks:backfill once after the release. It reads every stored Word template; a dry run
  stores nothing, EXECUTE=1 stores one result per template. It never changes a template or notifies anyone.

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Golden Angels;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Alpha AIF I" for the entity
  Given the fund has the template "Commitment letter" made from "clean"
  Given the fund has the template "FATCA fixed" made from "fatca_fixed"
  Given the fund has the template "Individual letter" made from "rule_1"

# E25 — Edge case: a dry run reports and stores nothing; the cards still say "Not checked yet"
Scenario: Backfill dry run
  When ops runs the template check backfill for the entity
  Then the template check backfill reports "3 checked, 1 with problems (rule 1: 1)"
  And the template check backfill reports "Dry run - nothing stored"
  And no template check is stored
  When I open the template "Individual letter"
  Then the template check card shows "Not checked yet"

# E26 — Edge case: EXECUTE=1 stores a result for every template; the cards show it
Scenario: Backfill execute
  When ops runs the template check backfill for the entity with EXECUTE=1
  Then the template "Commitment letter" has 1 stored check
  And the template "FATCA fixed" has 1 stored check
  And the template "Individual letter" has 1 stored check
  When I open the template "Individual letter"
  Then the template check card shows "⚠ 2 problems found"
  When I open the template "Commitment letter"
  Then the template check card shows "✓ No problems found"
