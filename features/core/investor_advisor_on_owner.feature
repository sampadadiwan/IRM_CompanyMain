Feature: An investor advisor on an opportunity, sale or deal
  The firm adds an advisor for one stakeholder straight from the Access Rights tab. The advisor sees it only while switched
  into that stakeholder. Before, this needed a relationship manager.
  Design: docs/rm_removal_plan.md, piece A.

  Background:
    Given Im logged in as a user "first_name=Gita" for an entity "name=Artha;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And the firm has the stakeholders "Kaveri Trust" and "Nilgiri LLP"

  Scenario Outline: Added from the <type> page, the advisor acts for that stakeholder only
    Given the firm has a <type> "Northstar"
    When I add the advisor "asha@meridian.example" of "Meridian Wealth" for "Kaveri Trust" from the Access Rights of "Northstar"
    Then "asha@meridian.example" is an advisor of "Kaveri Trust" on "Northstar" and of nobody else

    Examples:
      | type                  |
      | InvestmentOpportunity |
      | SecondarySale         |
      | Deal                  |

  Scenario: The advisor sees the opportunity after switching to the stakeholder
    Given the firm has a InvestmentOpportunity "Northstar"
    When I add the advisor "asha@meridian.example" of "Meridian Wealth" for "Kaveri Trust" from the Access Rights of "Northstar"
    And the advisor "asha@meridian.example" opens My Clients while switched into "Kaveri Trust"
    Then My Clients shows exactly these rows:
      | section            | client       | text      |
      | open_opportunities | Kaveri Trust | Northstar |

  # Error case: buyer and seller of the same sale see different things
  Scenario: An advisor cannot act on both sides of a sale for one stakeholder
    Given the firm has a SecondarySale "Lotus Sale"
    When I add the advisor "asha@meridian.example" of "Meridian Wealth" for "Kaveri Trust" from the Access Rights of "Lotus Sale"
    And I try to add "asha@meridian.example" for "Kaveri Trust" on "Lotus Sale" as "Seller"
    Then adding the advisor is refused with "already acts as Buyer"

  # Security: another firm's record cannot be named in the form
  Scenario: Another firm's opportunity is refused
    Given another firm has an opportunity "Zenith Deal"
    When I submit the advisor form for "Zenith Deal" with my own stakeholder "Kaveri Trust"
    Then no advisor was added

  Scenario: Removing the contact removes the access
    Given the firm has a InvestmentOpportunity "Northstar"
    When I add the advisor "asha@meridian.example" of "Meridian Wealth" for "Kaveri Trust" from the Access Rights of "Northstar"
    And I delete the contact "asha@meridian.example" of "Kaveri Trust"
    Then "asha@meridian.example" has no access left on "Northstar"
