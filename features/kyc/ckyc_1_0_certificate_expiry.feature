@ckyc @kyc
Feature: CKYC 1.0 certificate expiry email

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Acme Capital;entity_type=Investment Fund"
    And CKYC is enabled for the entity with a valid FI code

  Scenario: Fund's certificate about to expire
    Given "Acme Capital"'s CKYC signing certificate expires in 30 days
    When the nightly CKYC certificate check runs
    And the nightly CKYC certificate check runs
    Then CapHive operations get 1 CKYC certificate email naming "Acme Capital" and "signing"
    And the CKYC certificate email says "docs/operations/ckyc_1_3_setup.md"

  Scenario: Certificate not due yet
    Given "Acme Capital"'s CKYC signing certificate expires in 31 days
    When the nightly CKYC certificate check runs
    Then CapHive operations get 0 CKYC certificate emails naming "Acme Capital" and "signing"

  Scenario: No certificate on the connection
    When the nightly CKYC certificate check runs
    Then CapHive operations get 0 CKYC certificate emails naming "Acme Capital" and "signing"

  Scenario: Checked every night
    When I read the sidekiq-cron registrations from config/initializers/sidekiq.rb
    Then sidekiq-cron should run "CkycCertificateExpiryJob" on the cron "30 21 * * *"

  Scenario: The connection pages offer only the signing certificate
    Given "Acme Capital"'s CKYC signing certificate expires in 31 days
    And I am signed in as a CapHive super user
    When I open the CKYC connection for "Acme Capital"
    Then the connection page lists only the signing certificate
    When I open the edit form of the CKYC connection for "Acme Capital"
    Then the connection form offers only the signing certificate

  # CKYC 1.0 direct to CERSAI: openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/business-rules.md § 4

  Scenario: H22 CERSAI's certificate about to expire
    Given "Beta Ventures" has a direct "live" CKYC connection with key "fund-test" that is "Connected"
    And the date is "2027-08-25 09:00"
    When the nightly CKYC certificate check runs
    Then ops got 1 "CERSAI certificate for CKYC lookups expires" email
    And the CERSAI certificate email says "Sep 24, 2027"
    And the CERSAI certificate email says "Acme Capital"
    And the CERSAI certificate email says "Beta Ventures"

  @rack_test
  Scenario: H23 A fund's signing certificate about to expire
    Given the date is "2028-11-07 09:00"
    And "Acme Capital"'s CKYC signing certificate expires in 30 days
    When the nightly CKYC certificate check runs
    And the nightly CKYC certificate check runs
    Then CapHive operations get 1 CKYC certificate email naming "Acme Capital" and "signing"
    When I am signed in as a CapHive super user
    And I open the CKYC connection for "Acme Capital"
    Then the page shows "Expires in 30 days"

  @rack_test
  Scenario: H24 Download the signing certificate
    Given "Acme Capital"'s CKYC signing certificate expires in 300 days
    And I am signed in as a CapHive super user
    When I open the CKYC connection for "Acme Capital"
    Then the signing certificate's row shows its valid-until date
    When I click "Download" next to the signing certificate
    Then the download is "Acme Capital"'s signing certificate

  @rack_test
  Scenario: E34 There is no download for the private key
    Given I am signed in as a CapHive super user
    When I open the CKYC connection for "Acme Capital"
    Then the only certificate download offered is the signing certificate
    When I request the certificate download "signing_private_key" of "Acme Capital"
    Then the certificate download is not found and carries no key

  Scenario: E35 CERSAI's alert is not repeated
    Given the date is "2027-08-25 09:00"
    When the nightly CKYC certificate check runs
    And the date becomes "2027-08-26 09:00"
    And the nightly CKYC certificate check runs
    Then ops got 1 "CERSAI certificate for CKYC lookups expires" email

  Scenario: E36 A fund added after CERSAI's alert
    Given the date is "2027-08-25 09:00"
    And the nightly CKYC certificate check runs
    And "Beta Ventures" has a direct "live" CKYC connection with key "fund-test" that is "Connected"
    When the date becomes "2027-08-26 09:00"
    And the nightly CKYC certificate check runs
    Then ops got 1 "CERSAI certificate for CKYC lookups expires" email
    And "Beta Ventures"'s CKYC connection remembers the CERSAI alert for "2027-09-24"

  Scenario: E37 No connections, no CERSAI alert
    Given no fund has a CKYC connection
    And the date is "2027-08-25 09:00"
    When the nightly CKYC certificate check runs
    Then ops got 0 "CERSAI certificate for CKYC lookups expires" emails

  Scenario: X31 CERSAI's certificate file can't be read
    Given "Acme Capital"'s CKYC signing certificate expires in 30 days
    And CERSAI's certificate file cannot be read
    When the nightly CKYC certificate check runs
    Then CapHive operations get 1 CKYC certificate email naming "Acme Capital" and "signing"
    And ops got 0 "CERSAI certificate for CKYC lookups expires" emails
