# The "IO to SPV" preview: what would be created (openspec/changes/us-spv-vehicle-and-conversion, phase 2).
@funds
Feature: IO to SPV preview

  Background:
    Given I am the admin of an SPV firm
    And the SPV template "US co-invest" without a source fund
    And the opportunity "Northstar Robotics" with allocations locked
    And the three approved and allocated expressions of interest

  Scenario: H5 the preview lists the allocations
    When I preview the SPV
    Then the preview lists 3 rows totalling 396153.84 with accounts "F-0001" to "F-0003"
    And the preview plan runs at most 20 queries

  Scenario: E5 previewing creates nothing
    When I preview the SPV
    And I preview the SPV
    Then previewing created no records

  Scenario: E6 an unapproved expression of interest is left out
    Given a fourth expression of interest from "Delta" that is not approved
    When I preview the SPV
    Then "Delta" is listed as left out because "Not approved"

  Scenario: E7 a zero allocation is left out
    Given an approved expression of interest from "Delta" with no allocation
    When I preview the SPV
    Then "Delta" is listed as left out because "No allocation"

  Scenario: E8 the cap exactly met is not a blocker
    Given the SPV template "A three" with a cap of 3
    When I preview the SPV
    Then the preview has no blocker

  Scenario: E9 the same investor twice warns and counts once under the cap
    Given the SPV template "A three" with a cap of 3
    And a second expression of interest from "Harbor" allocated 30000
    When I preview the SPV
    Then the preview shows 4 rows
    And the SPV preview warns "Harbor has 2 expressions of interest"
    And the preview has no blocker

  Scenario: E10 a total above the raise only warns
    Given the allocation of "Lena" is raised by hand to 2500000
    When I preview the SPV
    Then the SPV preview warns "above the amount being raised"
    And the preview has no blocker

  Scenario: E11 the KYC states are shown
    Given "Lena" has an unverified KYC and "Cedar" has two KYCs, the older one verified
    When I preview the SPV
    Then the preview shows the KYC of "Harbor" as "Missing"
    And the preview shows the KYC of "Lena" as "Not verified"
    And the preview shows the KYC of "Cedar" as "Verified"
    And the SPV preview warns "Cedar: More than one KYC; latest verified used"

  Scenario: X10 unlocked allocations block
    Given the opportunity's allocations are unlocked
    When I preview the SPV
    Then the preview is blocked with "Lock allocations on this opportunity before creating the SPV."

  Scenario: allocations are locked from the opportunity page, which says what will happen
    Given the opportunity's allocations are unlocked
    When I lock the allocations from the opportunity page
    And I preview the SPV
    Then the preview has no blocker

  Scenario: X11 nothing allocated blocks
    Given every allocation is zero
    When I preview the SPV
    Then the preview is blocked with "No approved expression of interest has an allocation."

  Scenario: X12 more investors than the cap blocks and names them
    Given the SPV template "A two" with a cap of 2
    When I preview the SPV
    Then the preview is blocked with "3 investors, but this SPV allows 2. Over the limit: Cedar."

  Scenario: X13 an RM's expression of interest without an investor record blocks
    Given an RM's expression of interest for "Zed Capital" with no investor record
    When I preview the SPV
    Then the preview is blocked with "Approve this expression of interest again so its investor record is created: Zed Capital."

  # H13 — Happy path: whoever signs for the investor, and for the fund, is carried to the SPV
  Scenario: H13 the signatory emails are carried over
    Given the fund "Flagship I" with a commitment template
    And the fund "Flagship I" has the signatory "gp@example.com"
    And the SPV template "A with signatories"
    And "Lena" has a KYC signed by "lena@example.com"
    And "Harbor" named a signatory on the expression of interest
    When I preview the SPV
    Then the preview shows the signatory of "Lena" as "lena@example.com"
    And the preview does not warn about the fund's signatory
    When I create the SPV from the opportunity
    Then the SPV is signed for the fund by "gp@example.com"
    And the commitments are signed by "lena@example.com" for "Lena" and the named signatory for "Harbor"

  # E22 — Edge case: nobody known to sign is said before anything is created, and does not stop it
  Scenario: E22 missing signatory emails are warned about
    When I preview the SPV
    Then the SPV preview warns "Cedar: No signatory email"
    And the SPV preview warns "No fund signatory email"
    And the preview has no blocker
