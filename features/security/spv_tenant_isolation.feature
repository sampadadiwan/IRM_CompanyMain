# Who may reach the SPV screens and actions (openspec/changes/us-spv-vehicle-and-conversion, design Security).
@funds
Feature: SPV access

  Scenario: X4 a template cannot copy another firm's fund
    Given I am the admin of an SPV firm
    And Orion Capital, another firm with the SPV feature
    When I post a template that copies Orion's fund
    Then there are 0 SPV templates

  Scenario: X5 vehicle type and market cannot be set by request
    Given I am the admin of an SPV firm
    And the fund "Flagship I" with a commitment template
    When I post vehicle type and market on the fund "Flagship I"
    Then the fund "Flagship I" has no vehicle type or market

  Scenario: X6 a firm without the feature is refused
    Given I am the admin of a firm without the SPV feature
    And the opportunity "Northstar Robotics" with allocations locked
    And the three approved and allocated expressions of interest
    Then the SPV screens are refused
    And there is no SPV menu or button

  Scenario: X7 another firm is refused
    Given I am the admin of an SPV firm
    And the SPV template "US co-invest" without a source fund
    And the opportunity "Northstar Robotics" with allocations locked
    And the three approved and allocated expressions of interest
    And the SPV has been created from the opportunity
    And Orion Capital, another firm with the SPV feature
    When Orion's admin is signed in
    Then Priya's SPV "Northstar Robotics SPV" is refused to me
    When I post a new SPV and a creation from the opportunity
    Then nothing was created or removed
    When I post an undo of the SPV creation
    Then the SPV creation is still in place

  Scenario: X8 an investor is refused the SPV screens
    Given I am the admin of an SPV firm
    And the SPV template "US co-invest" without a source fund
    And the opportunity "Northstar Robotics" with allocations locked
    And the three approved and allocated expressions of interest
    When the LP "Lena" is signed in
    Then the SPV screens are refused

  Scenario: X9 an employee who is not an admin cannot create or undo
    Given I am the admin of an SPV firm
    And the SPV template "US co-invest" without a source fund
    And the opportunity "Northstar Robotics" with allocations locked
    And the three approved and allocated expressions of interest
    And the SPV has been created from the opportunity
    And Sam, an employee of my firm who is not an admin
    When Sam is signed in
    And I post a new SPV and a creation from the opportunity
    Then nothing was created or removed
    When I post an undo of the SPV creation
    Then the SPV creation is still in place

  # X29 — Error case: only a company admin of the SPV's own firm edits its EIN, exemptions and cap
  Scenario Outline: X29 editing an SPV's details is refused to others
    Given I am the admin of an SPV firm
    And Orion Capital, another firm with the SPV feature
    And Sam, an employee of my firm who is not an admin
    And my firm has the SPV "Quarry SPV"
    When <who> is signed in
    And I open and post the details of the SPV "Quarry SPV"
    Then the details of the SPV "Quarry SPV" are unchanged

    Examples:
      | who           |
      | Orion's admin |
      | Sam           |
