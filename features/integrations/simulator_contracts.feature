@integrations
Feature: Simulator contract checks — mocks can't drift from the systems they imitate
  Each connector's contracts.yml holds the requests its client makes and the answer shape the vendor documents.
  They run against the mock always, and against the vendor's sandbox only when the region has sandbox credentials.
  Worked examples: openspec/changes/integration-simulated-systems/business-rules.md (H7, E12, X11)

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on

  # H7 — Happy path: every connector's contracts pass on its mock
  @integration_stubs @rack_test
  Scenario Outline: H7 Contracts pass on the mock
    When the "<connector>" contract checks run against its mock
    Then every contract passes

    Examples:
      | connector   |
      | slack       |
      | salesforce  |
      | xero        |
      | xero_ledger |
      | webhook     |
      | hubspot     |
      | dynamics    |
      | sharepoint  |
      | google_drive |
      | box         |
      | quickbooks  |
      | zoho_books  |
      | tally       |
      | granola     |

  # E12 — Edge case: every mock declares contracts covering its client's requests; a wrong shape is reported
  @integration_stubs @rack_test
  Scenario: E12 Every mock declares checks
    Then the contract catalogue has no gaps
    When a Slack contract expects "revoked" to be a number
    Then the contract fails with "body.revoked is boolean, expected number"

  # X11 — Error case: without sandbox credentials the live run is skipped, not failed
  @integration_stubs @rack_test @contract_live
  Scenario: X11 Live run against the Slack sandbox
    When the Slack contract checks run against the sandbox
    Then every contract passes
