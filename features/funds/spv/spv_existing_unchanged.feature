# Existing funds and opportunities look and behave as before (openspec/changes/us-spv-vehicle-and-conversion).
@funds
Feature: Ordinary funds and opportunities are unchanged by SPVs

  Scenario: E1 with the SPV feature off
    Given I am the admin of a firm without the SPV feature
    And the fund "Flagship I" with a commitment template
    And an ordinary opportunity "Alpha IO"
    Then there is no SPV menu or button
    And the fund "Flagship I" can be viewed and edited as before
    And the opportunity menu has no SPV items
    And an expression of interest can still be added from the Interests tab

  Scenario: E1 with the SPV feature on
    Given I am the admin of an SPV firm
    And the fund "Flagship I" with a commitment template
    And an ordinary opportunity "Alpha IO"
    Then the fund "Flagship I" can be viewed and edited as before
    And the opportunity menu keeps its items and adds the SPV ones
    And an expression of interest can still be added from the Interests tab
