Feature: Relationship managers are retired
  No new relationship managers (RMs) are made, and the clean-up task closes the ones there are without widening what they see.
  Design: docs/rm_removal_plan.md, first release.

  Background:
    Given I am the admin of an SPV firm
    And an ordinary opportunity "Northstar Robotics"

  Scenario: A new contact of a stakeholder with the RM category gets no RM role
    When I add the contact "sam@bridge.example" to an RM stakeholder "Bridge Advisors"
    Then "sam@bridge.example" has no RM role

  # Security: losing the role must not leave them with what an ordinary investor sees
  Scenario: The clean-up closes the RM's access, and its dry run changes nothing
    Given "Bridge Advisors" is a relationship manager firm that can see the opportunity
    When the RM clean-up runs as a dry run
    Then the RM still has the role and their contact link
    When the RM clean-up runs for real
    Then no RM is left and their contact link is closed, not deleted
    When the former RM opens the opportunity
    Then the former RM is refused

  # An advisor's roles follow the client they are switched into, so a person decides
  Scenario: An advisor who also has the RM role is listed, not changed
    Given "priya@wealthwise.example" is an advisor at "Wealthwise Advisors"
    And the advisor also has the RM role
    When the RM clean-up runs for real
    Then the RM clean-up lists the advisor for review and leaves the role

  # Their interest for a named client is the client's only while the sender has the role
  Scenario: The clean-up is refused until an RM's interest for a named client is settled
    Given I also have the Approver role
    And a relationship manager's unapproved interest for "Dune Family", allocated 40000, with a KYC they hold
    And that relationship manager's firm has the RM category
    When the RM clean-up runs for real
    Then the RM clean-up is refused, listing the interest, and the RM still has the role and their contact link
    When I approve the interest for "Dune Family" with the Approve button
    And the RM clean-up runs for real
    Then no RM is left and their contact link is closed, not deleted
    And the KYC belongs to "Dune Family"

  # Approved, but without a KYC the SPV would still look for the client through the sender's role
  Scenario: An approved interest without a KYC also stops the clean-up, until it has one
    Given a relationship manager's unapproved interest for "Dune Family", allocated 40000, with a KYC they hold
    And that interest is approved without a KYC
    When the RM clean-up runs for real
    Then the RM clean-up is refused, listing the interest, and the RM still has the role
    Given the client's KYC is linked to that interest
    When the RM clean-up runs for real
    Then no RM is left

  # Security: what was shared with the RM firm must not open for a contact approved afterwards
  Scenario: A former RM's contact cannot be approved again while the RM's access rights are there
    Given "Bridge Advisors" is a relationship manager firm that can see the opportunity
    When the RM clean-up runs for real
    And I press Approve on the former RM's contact
    Then the former RM's contact is still not approved
    When I remove the RM firm's access right and press Approve on the contact
    Then the former RM's contact is approved

  # Security: the KYCs filed under the RM's firm are the clients'
  Scenario: A former RM cannot open or change a KYC filed under their firm by its address
    Given "Bridge Advisors" is a relationship manager firm that can see the opportunity
    And a client's KYC is filed under the RM's firm
    When the RM opens that KYC
    Then the RM sees the KYC
    When the RM clean-up runs for real
    Then the former RM is refused the KYC's page and its form

  Scenario: Switching into a client no longer gives an advisor the RM role back
    Given "asha@meridian.example" is an advisor of "Kaveri Trust" whose roles list RM
    When the RM clean-up runs for real
    And the advisor "asha@meridian.example" opens the dashboard while switched into "Kaveri Trust"
    Then "asha@meridian.example" has only the roles "investor, investor_advisor"

  Scenario: The clean-up leaves the RM's other contact links alone
    Given "Bridge Advisors" is a relationship manager firm that can see the opportunity
    And the RM is also a contact of an ordinary investor of another firm
    When the RM clean-up runs for real
    Then only the RM's link as a relationship manager is closed
