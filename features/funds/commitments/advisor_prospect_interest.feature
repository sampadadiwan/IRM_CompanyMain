@funds
Feature: An advisor sends a prospect's interest
  A firm gives an advisor Onboard on an opportunity. The advisor adds a prospect and their interest in one go: the
  stakeholder, the KYC and the interest are made on submit, and the firm then approves the interest. Before, a relationship
  manager typed the client's name on their own interest. Design: docs/rm_removal_plan.md, piece B.

  Background:
    Given I am the admin of an SPV firm
    And I also have the Approver role
    And the SPV template "US co-invest" without a source fund
    And an ordinary opportunity "Northstar Robotics"
    And "priya@wealthwise.example" is an advisor at "Wealthwise Advisors"

  Scenario: From the form to the SPV
    Given the admin gives "priya@wealthwise.example" Onboard on the opportunity
    And the opportunity asks for a KYC
    When the advisor sends an interest of 40000 for the prospect "Dune Family"
    Then "Dune Family" is a stakeholder with a KYC and an unapproved interest of 40000, and the advisor is their advisor
    # Asked for, so it holds up the approval until it is verified
    When the firm verifies the KYC of "Dune Family"
    And the admin approves and allocates the interest of "Dune Family" and creates the SPV
    Then the SPV's commitment of "Dune Family" uses their KYC and the advisor has access to the SPV

  # "Ask for KYC" is off unless the firm turns it on
  Scenario: Without a KYC, from the form to the SPV
    Given the admin gives "priya@wealthwise.example" Onboard on the opportunity
    When the advisor sends an interest of 40000 for the prospect "Dune Family"
    Then "Dune Family" has no KYC, an unapproved interest of 40000 and the advisor as their advisor
    When the admin approves and allocates the interest of "Dune Family" and creates the SPV
    Then the SPV's commitment of "Dune Family" has no KYC, is blocked until it has one, and the advisor has access to the SPV

  # All or nothing: a refused interest leaves no stakeholder behind
  Scenario: An amount below the smallest interest creates nothing
    Given the admin gives "priya@wealthwise.example" Onboard on the opportunity
    When the advisor sends an interest of 100 for the prospect "Dune Family"
    Then the prospect form is refused and no stakeholder "Dune Family" exists

  # Security: each door is closed without the permission, and once the opportunity is closed
  Scenario: Without Onboard on this opportunity the form is refused
    When the advisor opens the prospect form
    Then the advisor should be refused
    When the advisor posts a prospect "Dune Family" straight to the server
    Then no stakeholder "Dune Family" exists

  Scenario: An opportunity that no longer takes interests is refused
    Given the admin gives "priya@wealthwise.example" Onboard on the opportunity
    And the opportunity's last date has passed
    When the advisor posts a prospect "Dune Family" straight to the server
    Then no stakeholder "Dune Family" exists
    When the advisor opens Onboard LPs
    Then the advisor should see "No longer takes interests"

  # Security: the prospect must be new, so an advisor cannot attach themselves to a stakeholder the firm already has
  Scenario: An existing stakeholder is refused
    Given the admin gives "priya@wealthwise.example" Onboard on the opportunity
    When the advisor posts a prospect "Harbor" straight to the server
    Then the advisor is not an advisor of "Harbor"

  # ── Deals and secondary sales: the same permission, page and form ──

  Scenario Outline: An advisor brings a prospect to a <type>
    Given the firm has a <type> "Lotus"
    When the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    Then "priya@wealthwise.example" being given Onboard on "Lotus" is a security event
    # Onboard is not access to the record
    And the advisor cannot open "Lotus"
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then "Dune Family" is new to the firm, with no KYC and the advisor as their advisor on "Lotus"
    And the interest of "Dune Family" in "Lotus" waits for the firm as <record>

    Examples:
      | type          | record                   |
      | Deal          | a pending deal investor  |
      | SecondarySale | a buyer, not a seller    |

  Scenario Outline: A <type> that asks for a KYC
    Given the firm has a <type> "Lotus"
    When the admin turns on Ask for KYC on the form of "Lotus"
    Then the details of "Lotus" say Ask for KYC is on
    Given the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor sends an interest in "Lotus" for the prospect "Dune Family"
    Then "Dune Family" is new to the firm, with a KYC and the advisor as their advisor on "Lotus"

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | Deal                  |
      | SecondarySale         |

  # Security: the firm's setting decides, whatever the request says, and only those who can edit the deal change it
  Scenario: An advisor can neither add nor skip the KYC
    Given the firm has a Deal "Lotus"
    And the firm has a Deal "Orchid"
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    And the admin gives "priya@wealthwise.example" Onboard on "Orchid" from its page
    And "Orchid" asks for a KYC
    When the advisor posts a prospect "Dune Family" with a KYC and its email for "Lotus" straight to the server
    Then "Dune Family" was created with 0 KYCs and no KYC email
    When the advisor posts a prospect "Cedar Trust" for "Orchid" straight to the server
    Then "Cedar Trust" was created with 1 KYC and no KYC email
    When the advisor posts Ask for KYC to "Lotus" straight to the server
    Then "Lotus" still does not ask for a KYC

  # Security: neither Onboard on another record nor being someone's advisor on this one stands in for Onboard here
  Scenario Outline: Without Onboard on this very <type> every door is closed
    Given the firm has a <type> "Lotus"
    And the firm has a <type> "Orchid"
    And the admin gives "priya@wealthwise.example" Onboard on "Orchid" from its page
    And "priya@wealthwise.example" is the advisor of "Harbor" on "Lotus"
    When the advisor opens the prospect form of "Lotus"
    Then the advisor should be refused
    When the advisor posts a prospect "Dune Family" for "Lotus" straight to the server
    Then nothing was created for "Dune Family" and the refusal for "Lotus" is a security event

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | Deal                  |
      | SecondarySale         |

  Scenario Outline: A <type> that is closed takes no prospects
    Given the firm has a <type> "Lotus"
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    And "Lotus" is closed
    When the advisor posts a prospect "Dune Family" for "Lotus" straight to the server
    Then nothing was created for "Dune Family"
    When the advisor opens Onboard LPs
    Then the advisor should see "No longer takes interests"

    Examples:
      | type          |
      | Deal          |
      | SecondarySale |

  Scenario Outline: A stakeholder the firm already has is refused for a <type>
    Given the firm has a <type> "Lotus"
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor posts a prospect "Harbor" for "Lotus" straight to the server
    Then the advisor is not an advisor of "Harbor"

    Examples:
      | type          |
      | Deal          |
      | SecondarySale |

  # Error case: the sale's own limits, and nothing is left behind
  Scenario: A price outside the sale's range creates nothing
    Given the firm has a SecondarySale "Lotus"
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    When the advisor posts a prospect "Dune Family" at 900 a share for "Lotus" straight to the server
    Then nothing was created for "Dune Family"

  # Security: with a fund company's email the advisor would become an advisor of that company and see its stakeholders
  Scenario Outline: The email of a company that is not an investor is refused for a <type>
    Given the firm has a <type> "Lotus"
    And the admin gives "priya@wealthwise.example" Onboard on "Lotus" from its page
    And a "Investment Fund" company "Beta Capital" has the primary email "dune-family@example.com"
    When the advisor posts a prospect "Dune Family" for "Lotus" straight to the server
    Then the advisor is told the email can't be used, and nothing about "Beta Capital"
    And nothing was created for "Dune Family"
    And the advisor has nothing to do with "Beta Capital"

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | Deal                  |
      | SecondarySale         |

  # Security: the ordinary Grant Access request cannot carry Onboard
  Scenario: Onboard posted to Grant Access is dropped
    Given the firm has a Deal "Lotus"
    When the admin posts a Grant Access on "Lotus" for "priya@wealthwise.example" with Onboard
    Then "priya@wealthwise.example" can read "Lotus" but not onboard into it
    When the admin posts the edit of that access right on "Lotus" with Onboard
    Then "priya@wealthwise.example" can read and update "Lotus" but not onboard into it
