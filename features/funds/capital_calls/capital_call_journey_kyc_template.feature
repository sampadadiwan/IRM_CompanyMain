# Call and distribution notices follow the notice template's KYC setting
# Worked examples H5, E7: openspec/changes/archive/2026-11-28-template-kyc-verification-toggle/design.md#worked-examples
@funds
Feature: Notice templates and unverified KYC

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And the user has role "approver"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Alpha Fund I;currency=INR" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And each investor has a "verified" kyc linked to the commitment

  # H5 — Happy path: an unticked call notice template gives the unverified investor a notice, and Generate notices passes
  @rack_test
  Scenario: Unticked call notice template
    Given the entity's capital call journeys are seeded
    And the fund has capital call template
    And the template "Call Doc" is set to generate without verified KYC
    And there is a capital call "percentage_called=10"
    And 1 investor on the call has unverified KYC
    When the call's notice job runs
    Then every remittance on the call has a generated notice
    When the call's journey is evaluated
    Then the call's journey should show:
      | task             | status | message              |
      | Generate notices | passed | 2 notices generated |

  # E7 — Edge case: a ticked distribution template skips the unverified investor with "Investor Kyc not verified"
  @rack_test
  Scenario: Ticked distribution notice template
    Given the entity's capital distribution journeys are seeded
    And the fund has a Distribution Template
    And there is a capital distribution "title=Q3 2026 Exit Proceeds;income_cents=300000000;approved=false"
    And the KYC of 1 investor in the distribution is not verified
    When the distribution's notice job runs
    Then the payment of the investor with unverified KYC has no notice, and the others have one
    And the generation reported "Investor Kyc not verified"
