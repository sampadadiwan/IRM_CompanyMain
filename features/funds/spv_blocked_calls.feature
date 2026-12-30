# A US SPV member who is Blocked is neither asked for money nor recorded as paying it
# (openspec/changes/us-spv-investor-onboarding/business-rules.md, section 3).
@funds @us_spv
Feature: Capital calls and Blocked members of a US SPV

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"
    And "Maya Chen" is an individual investor with a KYC
    And "J. Romero" is an individual investor with a KYC
    And "Lee Park" is an individual investor with a KYC

  # H17 — Happy path: the call goes to the others, the sender is told, and the member gets it once eligible
  @us_site
  Scenario: Blocked member held back from a call
    Given the investor "Maya Chen" has an accepted declaration
    And the investor "Lee Park" has a declaration waiting for review
    And an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    When I send the notices of the call, warned that "J. Romero" is Blocked
    Then the call notice went to "Maya Chen, Lee Park"
    And the person sending is told "Call notice not sent to J. Romero"
    And the remittance of "J. Romero" says it cannot be sent because the investor is Blocked
    When the call's reminder is sent
    Then the call notice went to "Maya Chen, Lee Park"
    Given the investor "J. Romero" has an accepted declaration
    When I send the notices of the call
    Then the call notice went to "Maya Chen, Lee Park, J. Romero"

  # X9 — Error case: no payment is recorded from a Blocked member
  @us_site
  Scenario: Payment of a Blocked member refused
    Given the investor "Maya Chen" has an accepted declaration
    And an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    When I record a payment from "J. Romero"
    Then the payment is refused because "J. Romero is Blocked for this SPV — No eligibility declaration yet"
    When I record a payment from "Maya Chen"
    Then the payment from "Maya Chen" is recorded

  # X10 — Error case: a call whose remittances are created as paid
  @us_site
  Scenario: Blocked member not marked paid
    Given the investor "Maya Chen" has an accepted declaration
    And the investor "Lee Park" has an accepted declaration
    And a call of "Northstar SPV I" created as paid with "Maya Chen", "J. Romero" and "Lee Park"
    Then "Maya Chen" and "Lee Park" are paid and "J. Romero" is pending with no payment

  # E28 — Edge case: the India site holds a Blocked member back too
  Scenario: Blocked member held back on the India site
    Given the investor "Maya Chen" has an accepted declaration
    And the investor "Lee Park" has an accepted declaration
    And an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    When I send the notices of the call, warned that "J. Romero" is Blocked
    Then the call notice went to "Maya Chen, Lee Park"

  # E41 — Edge case: with the firm's SPV feature off there is no eligibility check, so nobody is held back
  Scenario: SPV feature switched off
    Given the firm's SPV feature is switched off
    And an approved call of "Northstar SPV I" with "Maya Chen", "J. Romero" and "Lee Park"
    When I send the notices of the call
    Then the call notice went to "Maya Chen, J. Romero, Lee Park"
    When I record a payment from "J. Romero"
    Then the payment from "J. Romero" is recorded
