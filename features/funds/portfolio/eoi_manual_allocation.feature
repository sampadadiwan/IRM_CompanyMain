# Re-running Allocate keeps the allocations people set by hand, and "Lock Allocations" stops it.
# IDs: openspec/changes/us-spv-vehicle-and-conversion/business-rules.md section 4
@funds
Feature: Allocations set by hand survive a re-allocation
  The raise is 2,000,000. Harbor asked for 1,000,000, Lena for 2,000,000 and Cedar for 1,000,000.

  Background:
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar

  Scenario: E18 with nothing set by hand everyone is scaled as before
    When I run Allocate on the opportunity
    Then the allocations are Harbor 500000.00, Lena 1000000.00 and Cedar 500000.00
    And no allocation is shown as set by hand
    And the Allocate popup "does not say" that hand-set allocations are kept

  Scenario: H11, H12 a hand-set allocation is kept until it is cleared
    When I run Allocate on the opportunity
    And I unapprove the interest of "Harbor"
    And I set the allocation of "Harbor" to 900000 by hand and approve it
    Then only "Harbor" is shown as set by hand
    And the Allocate popup "says" that hand-set allocations are kept
    When I run Allocate on the opportunity
    Then the allocations are Harbor 900000.00, Lena 733333.33 and Cedar 366666.66
    And "Harbor" does not see on their interest that it was set by hand
    When I go back to the calculated allocation for "Harbor"
    Then no allocation is shown as set by hand
    When I run Allocate on the opportunity
    Then the allocations are Harbor 500000.00, Lena 1000000.00 and Cedar 500000.00

  Scenario: E19 ticking Verified alone does not make an allocation hand-set
    When I run Allocate on the opportunity
    And I unapprove the interest of "Harbor"
    And I tick only Verified for "Harbor" under View Allocations
    Then no allocation is shown as set by hand

  Scenario: E20 an interest resized below its hand-set allocation goes back to the calculation
    Given I unapprove the interest of "Harbor"
    And I set the allocation of "Harbor" to 900000 by hand
    When I resize the interest of "Harbor" to 600000
    Then no allocation is shown as set by hand

  Scenario: X21 locked allocations cannot be run, set or cleared
    Given I unapprove the interest of "Harbor"
    And I set the allocation of "Harbor" to 900000 by hand
    And the opportunity's allocations are locked
    Then allocating, setting and clearing are not offered and are refused
    When I unlock the allocations from the opportunity page
    And I run Allocate on the opportunity
    Then the allocations are Harbor 900000.00, Lena 733333.33 and Cedar 366666.66

  Scenario: X22 allocations set by hand cannot pass the raise
    Given I unapprove the interest of "Harbor"
    And I set the allocation of "Harbor" to 900000 by hand
    And I unapprove the interest of "Lena"
    When I try to set the allocation of "Lena" to 1200000 by hand
    Then I am told that at most 1100000 is left of the raise
    And only "Harbor" is shown as set by hand

  Scenario: X24 a raise lowered below the hand-set allocations stops the run
    Given I unapprove the interest of "Harbor"
    And I set the allocation of "Harbor" to 900000 by hand
    And the opportunity's raise is lowered to 800000
    When I ask for Allocate on the opportunity
    Then I am told the allocations set by hand are more than the raise
    And the allocations are Harbor 900000.00, Lena 0.00 and Cedar 0.00

  # H19-6 — Error case: approving takes the Approver role under View Allocations and on a posted edit too
  Scenario: H19-6 someone without the Approver role allocates but does not approve
    Given I unapprove the interest of "Harbor"
    And I no longer have the Approver role
    When I look at the row of "Harbor" under View Allocations
    Then the row of "Harbor" says approval "Needs the Approver role"
    When I set the allocation of "Harbor" to 900000 by hand
    And I post an approval of "Harbor" through the allocation and the edit form
    Then the interest of "Harbor" is not approved

  # H19-7 — Happy path: approving here does all that the Approve button does
  Scenario: H19-7 approving a relationship manager's interest under View Allocations makes their client an investor
    Given a relationship manager sent an interest for "Dune Family" with the client's KYC
    When I approve the relationship manager's interest under View Allocations
    Then "Dune Family" is an investor of the firm
