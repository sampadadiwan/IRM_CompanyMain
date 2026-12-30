# What an investor may do with their own expressions of interest: name only themselves and their own KYCs, send one for
# each of their KYCs, and take one back without the firm losing what it filed on it.
# IDs: openspec/changes/us-spv-vehicle-and-conversion/business-rules.md section 4
@funds
Feature: An investor's own interests
  Harbor, Lena and Cedar are approved. Delta, who has the KYC "Delta KYC", asked for 50,000 and is waiting.

  Background:
    Given I am the admin of a firm without the SPV feature
    And an ordinary opportunity "Northstar Robotics"
    And approved interests of 1000000 from Harbor, 2000000 from Lena and 1000000 from Cedar
    And an interest of 50000 from "Delta" is waiting
    And "Delta" and "Lena" each have a KYC

  # X31 — Error case: the investor and the KYC come from the request, so another's are refused
  Scenario: X31 an investor cannot name another investor or another's KYC
    When the LP "Delta" is signed in
    And they post a new interest for "Lena" with no KYC
    Then it is refused and "Delta" still has 1 interest without a KYC
    When they post a new interest for "Delta" with the KYC of "Lena"
    Then it is refused and "Delta" still has 1 interest without a KYC
    When they change their interest to the KYC of "Lena"
    Then it is refused and "Delta" still has 1 interest without a KYC
    When they change their interest to the investor "Lena"
    Then it is refused and "Delta" still has 1 interest without a KYC

  # X31 — Error case: the same for the commitment a new KYC is to go on, whose id also comes from the request
  Scenario: X31 a new KYC goes on the investor's own commitment, never on another's
    Given "Delta" and "Lena" each have a commitment without a KYC
    When the LP "Delta" is signed in
    And they post the new KYC "Delta Two" for the commitment of "Lena"
    Then the KYC "Delta Two" is saved and the commitment of "Lena" has no KYC
    When they post the new KYC "Delta Three" for the commitment of "Delta"
    Then the commitment of "Delta" has the KYC "Delta Three"

  # H17, X32, X33 — a second interest is for another KYC, never the same one twice
  Scenario: H17 an investor sends a second interest for another of their KYCs
    Given "Delta" also has the KYC "Delta Trust"
    When the LP "Delta" is signed in
    Then they are not offered another interest
    When they choose "Delta KYC" on their interest
    And they express interest of 75000, choosing from the KYCs "Delta Trust"
    Then "Delta" has interests for "Delta KYC, Delta Trust"
    And they are not offered another interest
    # However it is sent
    When they post a new interest for "Delta" with the KYC of "Delta"
    Then it is not saved as "Investor kyc is already used by another of your interests in this opportunity"
    When they post a new interest for "Delta" with no KYC
    Then it is not saved as "Investor kyc must be chosen: you already have an interest in this opportunity"
    And "Delta" has interests for "Delta KYC, Delta Trust"

  # E28 — Edge case: withdrawing keeps the firm's notes and documents
  Scenario: E28 a withdrawn interest keeps what the firm filed on it
    Given the firm has the note "Wants a side letter" and the document "Call summary" on the interest of "Delta"
    When the LP "Delta" is signed in
    And they withdraw their interest in the opportunity
    Then "Delta" has no interest left
    When the firm looks at the opportunity again
    Then the quick filters are "All 3, Awaiting approval 0, Approved 3, Allocated 0, Set by hand 0, Withdrawn 1"
    When I choose the quick filter "Withdrawn"
    Then the interests listed are "Delta"
    When I open the interest of "Delta"
    Then it says it was withdrawn and can only be deleted
    And it still has the note "Wants a side letter" and the document "Call summary"
    And approving the withdrawn interest of "Delta" is refused
