@funds
Feature: Ask for KYC holds an investor back until the KYC is verified
  An opportunity, a deal and a secondary sale can ask for a KYC. The KYC is linked to the investor's interest or deal
  investor, both the investor and the advisor who brought them in can fill it in, and the investor does not move forward
  until the firm has verified it. A fund, opportunity, deal or sale can also name the KYC form it takes.
  Design: docs/onboarding/investor_onboarding_matrix.md

  Background:
    Given I am the admin of an SPV firm
    And I also have the Approver role
    And the firm uses secondary sales
    And an ordinary opportunity "Northstar Robotics"
    And "priya@wealthwise.example" is an advisor at "Wealthwise Advisors"

  Scenario Outline: From the advisor's form to moving forward in a <type>
    Given the firm has a <type> "Lotus"
    And "Lotus" asks for a KYC
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then the advisor is taken into "Dune Family" and their KYC, linked to their record in "Lotus"
    And the advisor can open the form of that KYC
    And the contacts of "Dune Family" have access to "Lotus"
    When the admin tries to move "Dune Family" forward in "Lotus"
    Then "Dune Family" has not moved in "Lotus", waiting for KYC
    When the firm verifies the KYC of "Dune Family"
    And the admin tries to move "Dune Family" forward in "Lotus"
    Then "Dune Family" has moved forward in "Lotus"

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | Deal                  |
      | SecondarySale         |

  # Security: being someone's advisor on one record opens the KYC linked there, and no other
  Scenario: The KYC opens only to those with access to the record it is linked to
    Given the firm has a Deal "Lotus"
    And the firm has a Deal "Orchid"
    And "Harbor" is in "Lotus" with a KYC that is not verified
    And "priya@wealthwise.example" is the advisor of "Harbor" on "Orchid"
    When the advisor opens the KYC of "Harbor"
    Then the KYC is refused
    Given "priya@wealthwise.example" is the advisor of "Harbor" on "Lotus"
    When the advisor opens the KYC of "Harbor"
    Then the KYC is shown
    When an employee without access to "Lotus" opens the KYC of "Harbor"
    Then the KYC is refused
    When an employee with access to "Lotus" opens the KYC of "Harbor"
    Then the KYC is shown

  Scenario Outline: An investor on their own with no KYC gets a blank one in a <type>
    Given the firm has a <type> "Lotus"
    And "Lotus" asks for a KYC
    And "Harbor" can see "Lotus"
    When "Harbor" sends an interest in "Lotus" as a "Non Individual"
    Then "Harbor" is on the page of a new "Non Individual" KYC, linked to their interest in "Lotus"
    And the link to that KYC was emailed to "Harbor"

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | SecondarySale         |

  Scenario Outline: An investor on their own with a KYC must pick it in a <type>
    Given the firm has a <type> "Lotus"
    And "Lotus" asks for a KYC
    And "Harbor" can see "Lotus"
    And "Harbor" has a KYC
    When "Harbor" sends an interest in "Lotus" without choosing a KYC
    Then the interest is refused because a KYC "must be chosen"
    When "Harbor" chooses their KYC and saves
    Then the interest of "Harbor" in "Lotus" uses that KYC and no other was made

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | SecondarySale         |

  # Security: the id comes from the request
  Scenario: The KYC of another investor is not accepted
    Given the firm has a SecondarySale "Lotus"
    And "Harbor" can see "Lotus"
    When "Harbor" posts an interest in "Lotus" with the KYC of another investor
    Then no interest was made in "Lotus"

  # Security: a forged request must not get an interest approved on somebody else's KYC, nor show it to an advisor
  Scenario: Staff cannot link another investor's KYC to an interest
    Given the firm has a InvestmentOpportunity "Lotus"
    And "Lotus" asks for a KYC
    And "Cedar" already has a verified KYC
    When the admin posts an interest of "Harbor" in "Lotus" with the KYC of "Cedar"
    Then the interest is refused because a KYC "belongs to another investor"
    Given an old interest of "Harbor" in "Lotus" is linked to the KYC of "Cedar"
    And "priya@wealthwise.example" is the advisor of "Harbor" on "Lotus"
    When the advisor opens the KYC of "Cedar"
    Then the KYC is refused

  # The other ways into a sale: marking an interest verified, and importing its allocation
  Scenario: A buyer without a verified KYC is not allocated
    Given the firm has a SecondarySale "Lotus"
    And "Lotus" asks for a KYC
    And "Harbor" is a pending buyer in "Lotus" with a KYC that is not verified
    When the admin allocates 50 shares to "Harbor" in "Lotus" and marks it verified
    Then "Harbor" is not verified as a buyer in "Lotus"
    And an imported allocation for "Harbor" in "Lotus" is refused, waiting for KYC

  Scenario: Steps and bulk changes in a deal
    Given the firm has a Deal "Lotus" with the steps "Intro, Diligence, Close"
    And "Harbor" is in "Lotus" with a KYC that is not verified
    And "Cedar" is in "Lotus" with a verified KYC
    And "Lotus" asks for a KYC
    When the admin marks the step of "Harbor" in "Lotus" as done
    Then "Harbor" is still on the step "Intro" of "Lotus", which is not done
    When the admin advances "Harbor" and "Cedar" in "Lotus" together
    Then "Harbor" is on the step "Intro" and "Cedar" is on the step "Diligence" of "Lotus"
    When the admin sets "Harbor" and "Cedar" in "Lotus" to "Active" together
    Then "Harbor" is "Pending" and "Cedar" is "Active" in "Lotus"
    # Declining is never held up
    When the admin sets "Harbor" and "Cedar" in "Lotus" to "Declined" together
    Then "Harbor" is "Declined" and "Cedar" is "Declined" in "Lotus"

  Scenario: Turning it on later undoes nothing
    Given the firm has a Deal "Lotus" with the steps "Intro, Diligence, Close"
    And "Harbor" is in "Lotus" with a KYC that is not verified
    When the admin changes "Harbor" in "Lotus" to "Active"
    And the admin turns on Ask for KYC on the form of "Lotus"
    Then "Harbor" is still "Active" in "Lotus", and their details can be edited

  # ── The KYC form ──

  Scenario: A prospect's KYC is on the form the opportunity takes, and the advisor is not asked
    Given the firm has the KYC forms "Default" and "GIFT"
    And the firm has a InvestmentOpportunity "Lotus"
    And the admin sets "Lotus" to ask for a KYC on the form "GIFT"
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then the advisor is taken into "Dune Family" and their KYC, linked to their record in "Lotus"
    And the KYC of "Dune Family" is on the form "GIFT"

  Scenario: A new fund that takes one KYC form
    Given the firm has the KYC forms "Default" and "GIFT"
    When the admin creates the fund "Gift Fund" that takes the KYC form "GIFT"
    Then the KYC form of "Gift Fund" can't be changed any more
    Given "Harbor" has KYCs on the forms "Default" and "GIFT"
    When the admin chooses "Harbor" on a new commitment to "Gift Fund"
    Then the KYCs to choose from are "Harbor GIFT KYC"
    # The page does not offer the other one, and the server refuses it too
    When the admin posts a commitment of "Harbor" to "Gift Fund" with their KYC on the form "Default"
    Then the commitment to "Gift Fund" is refused, naming the form "GIFT"
    When the admin adds a commitment of "Harbor" to "Gift Fund" with their KYC on the form "GIFT"
    Then "Harbor" has 1 commitment in "Gift Fund"

  Scenario: A fund with no KYC form set takes any
    Given the firm has the KYC forms "Default" and "GIFT"
    And the firm also has the fund "Open Fund"
    And "Harbor" has KYCs on the forms "Default" and "GIFT"
    When the admin chooses "Harbor" on a new commitment to "Open Fund"
    Then the KYCs to choose from are "Harbor Default KYC, Harbor GIFT KYC"
    When the admin adds a commitment of "Harbor" to "Open Fund" with their KYC on the form "Default"
    And the admin adds a commitment of "Harbor" to "Open Fund" with their KYC on the form "GIFT"
    Then "Harbor" has 2 commitments in "Open Fund"
    When the admin posts the KYC form "GIFT" to "Open Fund"
    Then "Open Fund" still takes any KYC form

  # Without a form set, every KYC of the investor is listed
  Scenario Outline: The KYCs listed on the interest form when the opportunity takes <takes>
    Given the firm has the KYC forms "Default" and "GIFT"
    And the firm has a InvestmentOpportunity "Lotus"
    And "Lotus" asks for a KYC
    And "Lotus" takes <takes>
    And "Harbor" has KYCs on the forms "Default" and "GIFT"
    When the admin chooses "Harbor" on a new interest in "Lotus"
    Then the KYCs to choose from are "<listed>"

    Examples:
      | takes               | listed                              |
      | the KYC form "GIFT" | Harbor GIFT KYC                     |
      | any KYC form        | Harbor Default KYC, Harbor GIFT KYC |
