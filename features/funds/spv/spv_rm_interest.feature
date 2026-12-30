# A relationship manager's interest: approving it moves the KYC to their client, so the SPV's commitment is the client's.
# IDs: openspec/changes/us-spv-vehicle-and-conversion/business-rules.md section 4
@funds
Feature: Approving a relationship manager's interest gives the KYC to their client

  Background:
    Given I am the admin of an SPV firm
    And I also have the Approver role
    And the SPV template "US co-invest" without a source fund
    And an ordinary opportunity "Northstar Robotics"
    And a relationship manager's unapproved interest for "Dune Family", allocated 40000, with a KYC they hold

  # H19-8 — Happy path: both ways of approving, then the SPV
  Scenario Outline: H19-8 approved <where>, the SPV's commitment goes to the client
    When I approve the interest for "Dune Family" <where>
    Then the KYC belongs to "Dune Family" and the move is in its audit trail
    When the allocations are locked and I create the SPV
    Then the SPV's only commitment is of "Dune Family" with that KYC

    Examples:
      | where                    |
      | with the Approve button  |
      | under View Allocations   |

  # H19-9 — Happy path: unapproving undoes the move
  Scenario: H19-9 unapproving gives the KYC back to the relationship manager
    When I approve the interest for "Dune Family" with the Approve button
    Then the KYC belongs to "Dune Family" and the move is in its audit trail
    When I unapprove the relationship manager's interest
    Then the KYC belongs to "Bridge Advisors"

  # H19-10 — Error case: the interest names a KYC the relationship manager does not hold
  Scenario Outline: H19-10 another investor's KYC is not moved, approved <where>
    Given the interest names the KYC of "Harbor" instead
    When I try to approve the interest for "Dune Family" <where>
    Then approving the interest is refused as "Investor kyc belongs to another investor"
    And the interest is not approved and the KYC belongs to "Harbor"

    Examples:
      | where                    |
      | with the Approve button  |
      | under View Allocations   |

  # H19-11 — Edge case: the client's own KYC was never the relationship manager's, so unapproving must not hand it over
  Scenario: H19-11 a KYC the client already holds stays with the client
    Given "Dune Family" is already an investor and the interest names their own KYC
    When I approve the interest for "Dune Family" with the Approve button
    And I unapprove the relationship manager's interest
    Then the KYC belongs to "Dune Family"

  # H19-12 — Error case: without a client record the commitment would go to the relationship manager
  Scenario: H19-12 not approved when the client cannot be made an investor
    Given my firm already has an investor "Dune Family" with another email
    When I try to approve the interest for "Dune Family" with the Approve button
    Then approving the interest is refused as "already exists in your stakeholder list"
    And the interest is not approved and the KYC belongs to "Bridge Advisors"
