@kyc
Feature: KRA lookup - request, answer, messages and reuse rule — retries and re-fetches

  Worked examples: openspec/changes/kra-lookup-phase-1/design.md#worked-examples
  KRA is faked below KycVerify#get_kra_pan_response, so the real request body is built and recorded.

  Background:
    Given an entity with a fund and an investor exists
    And only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"

  # H3 — Happy path: refreshing after a failure shows the stored answer without a new paid call
  @kra
  Scenario: Refresh after a failure does not ask KRA again
    Given KRA answers that the record is not found
    When I fetch KRA data for the KYC
    And I fetch KRA data for the KYC
    Then the fetch fails with "No KRA record was found for PAN ABCDE1234F"
    And the KRA registry was called 1 time

  # H7 — Happy path: support forces a re-fetch inside the 10-minute window; the call history records it
  @kra
  Scenario: Support forces a KRA re-fetch
    Given KRA returns the found record
    And the logged-in user has the support role
    When I fetch KRA data for the KYC
    And I send a forced KRA re-fetch
    Then the KRA registry was called 2 times
    And the KRA call history records a forced re-fetch

  # E5 — Edge case: an unchanged retry within 6 hours of a failure is refused and makes no call
  @kra
  Scenario: Unchanged retry refused after a failure
    Given KRA answers that the record is not found
    When I fetch KRA data for the KYC
    And the KRA answer is 10 minutes old
    And I fetch KRA data for the KYC
    Then the KRA registry was called 1 time
    And the KRA retry is refused with "Change the PAN or date of birth to try again"

  # E6 — Edge case: after "registry not responding", the same details may be retried at once
  @kra
  Scenario: Retry after KRA was down
    Given KRA times out
    When I fetch KRA data for the KYC
    And I fetch KRA data for the KYC
    Then the KRA registry was called 2 times

  # E7 — Edge case: a failure older than 6 hours may be retried with the same details
  @kra
  Scenario: Failure past its window is asked again
    Given KRA answers that the record is not found
    When I fetch KRA data for the KYC
    And the KRA answer is 7 hours old
    And I fetch KRA data for the KYC
    Then the KRA registry was called 2 times

  # X3 — Error case: re-fetching a found record within 10 minutes says so and makes no call
  @kra
  Scenario: Re-fetch of a found record within 10 minutes
    Given KRA returns the found record
    When I fetch KRA data for the KYC
    And the KRA answer is 2 minutes old
    And I re-fetch the KRA data from its page
    Then I should see the message "KRA was checked less than 10 minutes ago"
    And the KRA registry was called 1 time

  # X9 — Error case: a force from a user without the support role follows the normal reuse rule
  @kra
  Scenario: Non-support force is ignored
    Given KRA returns the found record
    When I fetch KRA data for the KYC
    And I send a forced KRA re-fetch
    Then the KRA registry was called 1 time
    And I should see the message "KRA was checked less than 10 minutes ago"
