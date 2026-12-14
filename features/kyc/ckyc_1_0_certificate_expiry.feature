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
