Feature: Accounting connectors — access and isolation (QuickBooks Online, Zoho Books, Tally)
  Worked examples: openspec/changes/accounting-connectors/business-rules.md § 5

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has portfolio companies "Rhea Tech"

  # S1 — Error case: a realmId that isn't Intuit's number is refused before any token call
  @security @integrations @rack_test
  Scenario: S1 Tampered realmId
    When I connect QuickBooks for "Rhea Tech" myself and the callback says realm "1/../../2"
    Then I am told "QuickBooks Online didn't accept the sign-in. Please click Connect again."
    And "Rhea Tech" has no "QuickBooks" connection
    And Intuit's token endpoint was not called

  # S2 — Error case: a realmId the granted token can't see (swapped on the callback) is refused, nothing saved
  @security @integrations @rack_test
  Scenario: S2 Realm the token can't see
    When I connect QuickBooks for "Rhea Tech" myself and the callback names realm "4620816365215316" that Intuit refuses
    Then I am told "QuickBooks Online didn't accept the sign-in. Please click Connect again."
    And "Rhea Tech" has no "QuickBooks" connection

  # S3 — Error case: an employee can't send a connect link for any accounting system
  @security @integrations @rack_test
  Scenario Outline: S3 Employee can't send links
    When an employee of my firm posts a "<system>" connect link for "Rhea Tech" directly
    Then no connect link exists for "Rhea Tech"

    Examples:
      | system     |
      | QuickBooks |

  # S4 — Error case: a simulated accounting connection never reaches the network
  @security @integrations @rack_test
  Scenario Outline: S4 Never the network
    Given "Rhea Tech" has a simulated "<system>" connection
    When a "<system>" fetch runs
    Then no request left CapHive for "<system>"

    Examples:
      | system     |
      | QuickBooks |
