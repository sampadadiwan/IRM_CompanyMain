@ckyc-http @kyc @security
Feature: CKYC 2.0 stays dark unless CKYC_VERSION is 2

  CKYC 1.0 is the live CKYC. CKYC 2.0 stays in the code but is not seen, reached or run.
  Rules and worked examples: openspec/changes/restore-ckyc-1-0/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Acme Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And CKYC and KRA are enabled for the entity with a valid FI code
    And the KYC "ABCDE1234F" of my firm has CKYC and KRA data

  @rack_test
  Scenario Outline: Setting not present, or not 2
    Given the CKYC version setting is "<value>"
    And the CKYC registry has one record for the PAN
    And the CKYC 2.0 lookup is watched
    When I start the CKYC lookup of the KYC with mobile "9820012345"
    Then the CKYC registry was searched 1 time
    And the CKYC 2.0 lookup was not used
    And the page shows "••••••2345"

    Examples:
      | value |
      |       |
      | v2    |
      | true  |
      | 1     |

  @rack_test
  Scenario Outline: Admin menu lists CKYC connections under both versions
    Given the CKYC version setting is "<value>"
    And I am signed in as a CapHive super user
    When I open the admin menu
    Then the admin menu lists "CKYC connections"

    Examples:
      | value |
      |       |
      | 2     |

  @rack_test
  Scenario: KYC page
    Given the server runs in the India region
    When I open my firm's KYC page
    Then the page does not show "Register with CKYC"
    And the page does not show "CKYC details"
    When my firm's KYC is saved again
    Then the KYC has no CKYC identity

  @rack_test
  Scenario: KYC list
    When I open the KYC list
    Then the page does not show "CKYC: Not registered"
    When I open the KYC list filtered to "not_registered"
    Then the page shows "Ravi Iyer"

  @rack_test
  Scenario: Users
    Given my firm has another user "Kiran"
    When I save that user with the CKYC officer designation "Compliance head"
    Then the user form had no CKYC officer fields
    And that user has no CKYC officer details

  Scenario: Consent e-sign hook
    When a CKYC consent form of the KYC is signed
    Then the CKYC consent download was not started

  Scenario: Background jobs
    Given the KYC has a CKYC 2.0 registration past its decision date
    When the CKYC 2.0 background jobs run
    Then the CKYC 2.0 registration is still awaiting a decision

  Scenario Outline: No usable connection
    Given the fund's CKYC connection is "<state>"
    When CKYC is switched off and on again for the entity
    Then the entity is not saved: "CKYC needs a tested Live connection first"

    Examples:
      | state      |
      | missing    |
      | not_tested |
      | failed     |

  Scenario: Tested connection
    When CKYC is switched off and on again for the entity
    Then the entity saves with CKYC on

  Scenario: No FI code
    When the entity's FI code is cleared
    Then the entity is not saved: "FI code is required to enable CKYC"

  @rack_test
  Scenario Outline: Direct address by a fund user
    Given the KYC has CKYC 2.0 records
    When I request the CKYC 2.0 address "<address>"
    Then I am denied access

    Examples:
      | address                |
      | ckyc details           |
      | update ckyc details    |
      | ckyc register          |
      | ckyc update            |
      | ckyc districts         |
      | ckyc consent           |
      | send ckyc consent form |
      | use ckyc uploaded form |
      | ckyc face auth         |
      | submission matches     |
      | submission decide      |

  @rack_test
  Scenario: Other firm's CKYC data
    Given I am signed in as a company admin of another firm "Beta Capital"
    When I open the CKYC OTP step of the KYC with mobile "9820012345"
    Then I am denied access
    When I open the choose-a-record page of the KYC's CKYC data
    Then I am denied access
