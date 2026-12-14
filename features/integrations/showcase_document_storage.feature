@integrations
Feature: Showcase scenarios for document storage
  Each storage system has a "Call notice →" scenario that runs CapHive's real document event, delivery job, connector
  and client against the simulated system, connecting it on first run. Worked examples:
  openspec/changes/document-storage-sync/business-rules.md § 6

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared

  # H11 — Happy path: approved call notice → storage, replaced → version 2
  @integration_stubs @rack_test
  Scenario Outline: H11 Call notice → storage
    When I run all of the scenario "<key>"
    Then the run of "<key>" is "passed"
    And step 5 of "<key>" shows "Showcase Fund I / Showcase LP 01 / Capital call notices" in the vendor column
    And step 7 of "<key>" shows "version 2" in the vendor column

    Examples:
      | key                    |
      | notice_to_sharepoint   |
      | notice_to_google_drive |
      | notice_to_box          |

  # E14 — Edge case: run twice, the second run reuses the simulated connection
  @integration_stubs @rack_test
  Scenario: E14 Run twice
    When I run all of the scenario "notice_to_box"
    And I reset the run of "notice_to_box"
    And I run all of the scenario "notice_to_box"
    Then the run of "notice_to_box" is "passed"
    And my entity has 1 Box connection
