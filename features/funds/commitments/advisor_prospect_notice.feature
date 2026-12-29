@funds
Feature: The firm is told when an advisor brings a prospect
  One email and one in-app notice for each prospect an outside advisor sends for an opportunity, a deal or a secondary sale.
  They go to the active employees with that tag (IO, Deal, Secondary) or, with nobody tagged, to every active employee.
  Onboarding into a fund, and anything the firm's own staff add, tells nobody.

  # Dora's tag merely contains the right one; Gus has it but has left
  Background:
    Given I am the admin of an SPV firm
    And "priya@wealthwise.example" is an advisor at "Wealthwise Advisors"

  Scenario Outline: The staff tagged <tag> are told, once
    Given the firm has a <type> "Lotus"
    And the firm employs "Tara" tagged "Kpi, <tag>", "Dora" tagged "<tag>ership" and "Gus" tagged "<tag>", who has left
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then "Dune Family" is new to the firm, with no KYC and the advisor as their advisor on "Lotus"
    And only "Tara" is told once of the prospect "Dune Family" in "Lotus"

    Examples:
      | type                  | tag       |
      | InvestmentOpportunity | IO        |
      | Deal                  | Deal      |
      | SecondarySale         | Secondary |

  Scenario Outline: With nobody tagged for a <type> every active employee is told, once
    Given the firm has a <type> "Lotus"
    And the firm employs "Tara" tagged "Kpi", "Dora" tagged "Tasks" and "Gus" tagged "<tag>", who has left
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then "Dune Family" is new to the firm, with no KYC and the advisor as their advisor on "Lotus"
    And only "the admin, Tara, Dora" are told once of the prospect "Dune Family" in "Lotus"

    Examples:
      | type                  | tag       |
      | InvestmentOpportunity | IO        |
      | Deal                  | Deal      |
      | SecondarySale         | Secondary |

  # The sale's Notify Employees get its own interest email, so not this one as well
  Scenario: Someone the sale already notifies gets one email, not two
    Given the firm has a SecondarySale "Lotus"
    And the firm employs "Tara" tagged "Secondary", "Dora" tagged "Secondary" and "Gus" tagged "Secondary", who has left
    And the sale "Lotus" notifies "Tara" of its interests
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then "Dune Family" is new to the firm, with no KYC and the advisor as their advisor on "Lotus"
    And only "Dora" is told once of the prospect "Dune Family" in "Lotus"
    And "Tara" has one email about the prospect "Dune Family"

  Scenario: A deal investor added by the firm's own staff tells nobody
    Given the firm has a Deal "Lotus"
    And an ordinary investor "Harbor" of the firm
    When the admin adds "Harbor" to the deal "Lotus" on the deal investor form
    Then nobody at the firm is told of a prospect

  # Everything is saved by then, so the advisor sees success and does not send it twice
  Scenario Outline: A notice that fails does not fail the onboarding for a <type>
    Given the firm has a <type> "Lotus"
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    And the notice to staff fails
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then "Dune Family" is new to the firm, with no KYC and the advisor as their advisor on "Lotus"

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | Deal                  |

  Scenario: Onboarding one LP into a fund tells nobody
    Given there is a fund "name=Alpha AIF I" for the entity
    And the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
    When the advisor onboards "Rahul Mehta" into "Alpha AIF I" through the wizard
    Then the advisor should be taken into her new client "Rahul Mehta"
    And nobody at the firm is told of a prospect

  Scenario: Onboarding a sheet into a fund tells nobody
    Given there is a fund "name=Alpha AIF I" for the entity
    And the fund admin gives "priya@wealthwise.example" Onboard on "Alpha AIF I"
    And an onboarding import sheet with the rows
      | Stakeholder Name | Primary Email   | Category    | Fund Close  | Folio Id |
      | Sheet LP One     | one@example.com | Prospective | First Close | F-S1     |
    When the advisor uploads the sheet for "Alpha AIF I"
    Then the onboarding import should have imported 1 row and failed 0
    And nobody at the firm is told of a prospect
