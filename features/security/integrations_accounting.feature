@integrations @security
Feature: Accounting connectors — access and isolation (QuickBooks Online, Zoho Books, Tally)
  Worked examples: openspec/changes/accounting-connectors/business-rules.md § 5

  Background:
    Given Im logged in as a user "first_name=Meera;last_name=Shah" for an entity "name=Alpha Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And my entity has portfolio companies "Rhea Tech"

  # S1 — Error case: a realmId that isn't Intuit's number is refused before any token call
  @security @integration_stubs @rack_test
  Scenario: S1 Tampered realmId
    When I connect QuickBooks for "Rhea Tech" myself and the callback says realm "1/../../2"
    Then I am told "QuickBooks Online didn't accept the sign-in. Please click Connect again."
    And "Rhea Tech" has no "QuickBooks" connection
    And Intuit's token endpoint was not called

  # S2 — Error case: a realmId the granted token can't see (swapped on the callback) is refused, nothing saved
  @security @integration_stubs @rack_test
  Scenario: S2 Realm the token can't see
    When I connect QuickBooks for "Rhea Tech" myself and the callback names realm "4620816365215316" that Intuit refuses
    Then I am told "QuickBooks Online didn't accept the sign-in. Please click Connect again."
    And "Rhea Tech" has no "QuickBooks" connection

  # S5 — Error case: a sign-in server that isn't Zoho's would receive CapHive's client secret: refused before any call
  @security @integration_stubs @rack_test
  Scenario: S5 Forged Zoho sign-in server
    When I connect Zoho Books for "Rhea Tech" myself and the callback names the sign-in server "https://accounts.zoho.in.evil.example"
    Then I am told "Zoho Books didn't accept the sign-in. Please click Connect again."
    And Zoho's token endpoint was not called
    And "Rhea Tech" has no "Zoho Books" connection

  # S6 — Error case: an API domain that isn't Zoho's would receive the token: refused, nothing saved
  @security @integration_stubs @rack_test
  Scenario: S6 Forged Zoho API domain
    When I connect Zoho Books for "Rhea Tech" myself and Zoho's token answer names the API domain "https://books.evil.example"
    Then I am told "Zoho Books didn't accept the sign-in. Please click Connect again."
    And no request went to "books.evil.example"
    And "Rhea Tech" has no "Zoho Books" connection

  # S3 — Error case: an employee can't send a connect link for any accounting system
  @security @integration_stubs @rack_test
  Scenario Outline: S3 Employee can't send links
    When an employee of my firm posts a "<system>" connect link for "Rhea Tech" directly
    Then no connect link exists for "Rhea Tech"

    Examples:
      | system     |
      | QuickBooks |
      | Zoho Books |
      | Tally      |

  # S4 — Error case: a simulated accounting connection never reaches the network
  @security @integration_stubs @rack_test
  Scenario Outline: S4 Never the network
    Given "Rhea Tech" has a simulated "<system>" connection
    When a "<system>" fetch runs
    Then no request left CapHive for "<system>"

    Examples:
      | system     |
      | QuickBooks |
      | Zoho Books |
      | Tally      |

  # S7 — Error case: an uploaded file with a DTD or entity declaration (XML bomb, external entity) is refused unread
  @security @integration_stubs @rack_test
  Scenario: S7 XML with entities
    Given "Rhea Tech" has a simulated "Tally" connection
    When I upload a file containing "<?xml version=\"1.0\"?><!DOCTYPE x [<!ENTITY e SYSTEM \"file:///etc/passwd\">]><ENVELOPE>&e;</ENVELOPE>" on the connection page
    Then I should see "That file isn't a Tally XML export"
    And the connection has no passes

  # S8 — Error case: an employee can't upload books, and another firm's admin can't reach the connection
  @security @integration_stubs @rack_test
  Scenario: S8 Who may upload
    Given "Rhea Tech" has a simulated "Tally" connection
    When an employee of my firm posts the simulated Tally company's export to the connection directly
    Then the connection has no passes
    Given there is another tenant "Beta Partners" with a fund "Beta Fund"
    When an admin of "Beta Partners" posts the simulated Tally company's export to the connection directly
    Then the connection has no passes

  # S9 — Error case: a founder's Tally link uploads once; a second upload is refused
  @security @integration_stubs @rack_test
  Scenario: S9 Link used once
    Given a simulated "Tally" connect link was sent for "Rhea Tech" to "kiran@rheatech.in"
    And the founder opens the link and uploads the simulated Tally company's export
    When the founder posts the export to the link again
    Then the founder sees "This link has expired. Ask Alpha Capital for a new one."
    And "Rhea Tech" has 1 "Tally" connection
