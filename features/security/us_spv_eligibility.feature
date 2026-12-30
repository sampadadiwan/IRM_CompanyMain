# Security table of openspec/changes/us-spv-investor-onboarding/design.md: who may decide, see and open what.
# X2, X3, X5 and X7 are in the feature files of their phases.
@security @us_spv @us_site
Feature: US SPV eligibility access

  Background:
    Given Juniper Ventures runs the US SPV "Northstar SPV I"
    And "Maya Chen" is an individual investor with a KYC

  # Item 1 — a decision needs KYC approval
  Scenario: Employee without KYC approval cannot accept
    Given the investor "Maya Chen" has a declaration waiting for review
    When an employee without KYC approval posts an acceptance for "Maya Chen"
    Then the declaration of "Maya Chen" is still waiting for review

  # Item 3 — the status, the expiry and the exclusions are never taken from the form
  Scenario: Crafted fields are ignored
    When I post a declaration for "Maya Chen" that says it is already accepted
    Then the declaration of "Maya Chen" is still waiting for review
    And the declaration of "Maya Chen" has no expiry and no exclusions

  # Item 2 — an investor who can open the fund still cannot see its members
  Scenario: Investor cannot open the members tab
    Given "Maya Chen" has committed $1000 to "Northstar SPV I"
    When the investor "Maya Chen" opens the members eligibility of "Northstar SPV I"
    Then no member is shown

  # Item 8 — evidence is open to its own investor and nobody else's
  Scenario: Evidence stays with its investor
    Given "Wei Tan" is an individual investor with a KYC
    And the investor "Maya Chen" has a declaration waiting for review
    And the declaration of "Maya Chen" has the evidence "CPA letter"
    When the investor "Maya Chen" opens that evidence
    Then the evidence is shown
    # Even with the KYC's folder shared with them by mistake
    When the KYC folder of "Maya Chen" is shared with "Wei Tan"
    And the investor "Wei Tan" opens that evidence
    Then the evidence is not shown

  # X15 — Error case: nobody answers for an SPV the KYC is not in
  Scenario: SPV of somebody else
    Given "Wei Tan" is an individual investor with a KYC
    And "Wei Tan" has committed $1000 to "Northstar SPV I"
    And the SPV "Northstar SPV I" has the required checkbox "I accept the terms"
    When the investor "Maya Chen" opens the declaration and the statements of "Northstar SPV I"
    Then neither is shown

  # X16 — Error case: only a company admin of the SPV's own firm sets the wording
  Scenario Outline: Declaration settings refused to others
    Given the firm has the SPV feature
    And a user of another firm on the US site
    When <who> opens and posts the declaration settings of "Northstar SPV I"
    Then the SPV "Northstar SPV I" still has the standard wording

    Examples:
      | who                                 |
      | the user of another firm            |
      | an employee who is not an admin     |
      | the investor "Maya Chen"            |

  # X17 — Error case: the fund cannot tick a statement for the investor, which would lift its own hold
  Scenario: Fund cannot tick for the investor
    Given "Maya Chen" has committed $1000 to "Northstar SPV I"
    And the SPV "Northstar SPV I" has the required checkbox "I accept the terms"
    When I open the statements of "Maya Chen" for "Northstar SPV I" and post them ticked
    Then no statement is answered
