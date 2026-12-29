# SPVs as a kind of fund, and SPV templates (openspec/changes/us-spv-vehicle-and-conversion, phase 1).
# IDs are the rows of business-rules.md.
@funds
Feature: SPV vehicle and templates

  Background:
    Given I am the admin of an SPV firm
    And the fund "Flagship I" with a commitment template

  Scenario: H1 a template is saved and listed
    When I save an SPV template named "US co-invest" with unit class "Member" and carry "20"
    Then the template "US co-invest" is listed

  Scenario: H2 a new SPV is made from a template
    Given the SPV template "US co-invest"
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    Then the SPV "Northstar SPV I, LLC" has unit class "Member", carry 20, prefix "F-", 1 document template and 0 commitments

  Scenario: H3 the SPV appears as a fund and as an SPV
    Given the SPV template "US co-invest"
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    Then the SPV "Northstar SPV I, LLC" is in the Funds list and the SPVs list

  Scenario: H4 the details card shows the SPV facts with the EIN masked
    Given the SPV template "US co-invest"
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    Then the SPV details card of "Northstar SPV I, LLC" shows:
      | Northstar Robotics |
      | 506(b)             |
      | 3(c)(1)            |
      | 0 of 100           |
      | •••••4471          |

  Scenario: E1 an ordinary fund shows nothing new
    Then the fund "Flagship I" shows no SPV details and is not in the SPVs list

  Scenario: E2 editing a template leaves its SPVs alone
    Given the SPV template "US co-invest"
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    And I change the carry of the template "US co-invest" to "15"
    Then the SPV "Northstar SPV I, LLC" still has carry 20

  Scenario: E3 a template without a source fund copies no documents
    Given the SPV template "US co-invest" without a source fund
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    Then the SPV "Northstar SPV I, LLC" has unit class "Member", carry 20, prefix "F-", 0 document templates and 0 commitments

  Scenario: E4 a blank cap reads No cap
    Given the SPV template "US co-invest" with no cap under 3(c)(7)
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    Then the SPV details card of "Northstar SPV I, LLC" shows:
      | 3(c)(7)     |
      | 0 of No cap |

  Scenario: X1 an invalid template is not saved
    When I save an SPV template named "" with unit class "" and carry "120"
    Then the SPV template is refused with "Name can't be blank"
    And the SPV template is refused with "Default unit type can't be blank"
    And the SPV template is refused with "Carry must be less than or equal to 100"
    And there are 0 SPV templates

  Scenario: X2 a template name is used once
    Given the SPV template "US co-invest"
    When I save an SPV template named "US co-invest" with unit class "Member" and carry "20"
    Then the SPV template is refused with "Name has already been taken"
    And there are 1 SPV templates

  Scenario: X3 an SPV cannot take the name of another fund
    Given the SPV template "US co-invest"
    When I create the SPV "Flagship I" from the template "US co-invest"
    Then the SPV is refused with "A fund called Flagship I already exists."
    And there are 0 SPV funds

  # H14 — Happy path: a company admin completes the SPV's facts after it was made; a blank EIN keeps the stored one
  Scenario: H14 a company admin edits the EIN, exemptions and cap of an SPV
    Given the SPV template "US co-invest"
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    And I change the SPV "Northstar SPV I, LLC" to EIN "98-7651234", "506(c)", "3(c)(7)" and a cap of "250"
    Then the SPV details card of "Northstar SPV I, LLC" shows:
      | 506(c)    |
      | 3(c)(7)   |
      | 0 of 250  |
      | •••••1234 |
    When I change the SPV "Northstar SPV I, LLC" to EIN "", "506(b)", "3(c)(7)" and a cap of ""
    Then the SPV details card of "Northstar SPV I, LLC" shows:
      | 506(b)      |
      | 0 of No cap |
      | •••••1234   |

  # X30 — Error case: a cap below the investors already in
  Scenario: X30 the cap cannot go below the investors in the SPV
    Given the SPV template "US co-invest"
    When I create the SPV "Northstar SPV I, LLC" from the template "US co-invest"
    And 2 investors are in the SPV "Northstar SPV I, LLC"
    And I change the SPV "Northstar SPV I, LLC" to EIN "", "506(b)", "3(c)(1)" and a cap of "1"
    Then the SPV is refused with "can't be below the 2 investors already in this SPV"
