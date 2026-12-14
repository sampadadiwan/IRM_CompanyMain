@core @api
Feature: Editing an import upload renames it and changes nothing else
  An upload's type, owner, entity and status are fixed when it is created and imported. An edit that sends them
  is accepted for the name only, so a firm user cannot turn an upload into a FundFormula one (support-only on
  create, H7) or rewrite its status. Firm users may still rename, delete and delete the data of their uploads.
  Brief: docs/security/eval_entry_points_fixes.md#ev4

  Background:
    Given there is a user "first_name=Meera" for an entity "name=Acme Capital;entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the entity has "enable_import_uploads" permission
    And there is a fund "name=Acme Growth Fund I;currency=INR" for the entity
    And I have an API token
    And the fund has a completed "FundUnit" upload "Fund units import"

  # EV4-X1 — Edge case: a fund manager's edit cannot change the upload's type to FundFormula, nor its status
  @security
  Scenario: EV4-X1 An edit cannot change an upload's type or status
    When "me" sends PATCH "/import_uploads/{import_upload}.json" with:
      """
      {"import_upload": {"import_type": "FundFormula", "status": "Pending", "error_text": "x"}}
      """
    Then the API status is 200
    And the upload "Fund units import" still has the type "FundUnit" and the status "Completed"

  # EV4-H1 — Happy path: the fund manager can still rename their upload
  @security
  Scenario: EV4-H1 An edit renames the upload
    When "me" sends PATCH "/import_uploads/{import_upload}.json" with:
      """
      {"import_upload": {"name": "Fund units, March"}}
      """
    Then the API status is 200
    And the API answer at "name" is "Fund units, March"
    And the upload "Fund units, March" still has the type "FundUnit" and the status "Completed"
