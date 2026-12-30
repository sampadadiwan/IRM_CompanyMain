Feature: My Clients
  An investor advisor sees what all their clients have going on in one place: interests, open opportunities, bids and
  offers, deals and payments. Nothing shows that switching into each client would not show.
  Design: docs/rm_removal_plan.md, piece C. Access: AdvisorClientAccess.

  Background:
    Given Im logged in as a user "first_name=Gita" for an entity "name=Artha;entity_type=Investment Fund;currency=INR"
    And the user has role "company_admin"
    And there is a fund "name=Artha Select;currency=INR" for the entity
    And the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Kaveri Trust" with folio "K1" and a "verified" KYC
    And the report has advisor "asha@meridian.example" of "Meridian Wealth" for client "Nilgiri LLP" with folio "N1" and a "verified" KYC
    And the advisor "asha@meridian.example" acts for these clients:
      | client       | type                  | name          | side  |
      | Kaveri Trust | InvestmentOpportunity | Northstar     |       |
      | Nilgiri LLP  | InvestmentOpportunity | Southwind     |       |
      | Kaveri Trust | SecondarySale         | Lotus Sale    | Buyer |
      | Nilgiri LLP  | Deal                  | Tamarind Deal |       |
    # Every client has something in everything: what was not granted for that client must stay hidden
    And "Kaveri Trust" and "Nilgiri LLP" both sent an interest in "Northstar"
    And "Kaveri Trust" and "Nilgiri LLP" both have a bid and an offer in "Lotus Sale"
    And "Kaveri Trust" and "Nilgiri LLP" are both investors in the deal "Tamarind Deal"
    And both folios have a call due now, and one paid two years ago

  # Happy path and security in one: each section has exactly what was granted for that client
  Scenario: The advisor sees every client's records, and only those granted for that client
    When the advisor "asha@meridian.example" opens My Clients while switched into "Kaveri Trust"
    Then My Clients shows exactly these rows:
      | section            | client       | text                          |
      | interests          | Kaveri Trust | Northstar                     |
      | open_opportunities | Nilgiri LLP  | Southwind                     |
      | bids_and_offers    | Kaveri Trust | Buying                        |
      | deals              | Nilgiri LLP  | Tamarind Deal                 |
      | payments           | Kaveri Trust | Capital call: Due now         |
      | payments           | Nilgiri LLP  | Capital call: Due now         |
    And the My Clients cards count the rows below them
    # The firm's own notes on the investor are never on the page
    And My Clients does not mention "Too small for us"
    When I open the My Clients row of "Nilgiri LLP" in "open_opportunities"
    Then I am switched to "Nilgiri LLP" and see "Southwind"

  # A withdrawn interest no longer takes part, so the client may send another
  Scenario: A withdrawn interest is not waiting for approval, and its opportunity is open again
    Given "Kaveri Trust" has withdrawn the interest in "Northstar"
    When the advisor "asha@meridian.example" opens My Clients while switched into "Kaveri Trust"
    Then My Clients shows exactly these rows:
      | section            | client       | text                  |
      | open_opportunities | Kaveri Trust | Northstar             |
      | open_opportunities | Nilgiri LLP  | Southwind             |
      | bids_and_offers    | Kaveri Trust | Buying                |
      | deals              | Nilgiri LLP  | Tamarind Deal         |
      | payments           | Kaveri Trust | Capital call: Due now |
      | payments           | Nilgiri LLP  | Capital call: Due now |

  Scenario: Filters narrow the list and the Excel has the same rows
    When the advisor "asha@meridian.example" opens My Clients while switched into "Kaveri Trust"
    And I filter My Clients by "Client" "Nilgiri LLP"
    Then My Clients shows exactly these rows:
      | section            | client      | text                  |
      | open_opportunities | Nilgiri LLP | Southwind             |
      | deals              | Nilgiri LLP | Tamarind Deal         |
      | payments           | Nilgiri LLP | Capital call: Due now |
    And the My Clients Excel has the same rows as the page
    # A client id typed into the address gives nothing extra
    When I open My Clients filtered to a company that is not my client
    Then My Clients is empty

  # Each of the ways access ends takes that client's rows away
  Scenario Outline: <what> hides the client's rows
    Given <what> for "asha@meridian.example" and "Nilgiri LLP"
    When the advisor "asha@meridian.example" opens My Clients while switched into "Kaveri Trust"
    Then My Clients does not mention "Nilgiri LLP"
    And My Clients mentions "Kaveri Trust"

    Examples:
      | what                              |
      | the advisor grant is removed      |
      | the contact is no longer approved |
      | every module is switched off      |

  Scenario: The dashboard widget starts on the client picked in the top bar
    When the advisor "asha@meridian.example" opens the dashboard while switched into "Kaveri Trust"
    Then the My Clients widget mentions "Northstar" and not "Tamarind Deal"
    When I choose every client in the My Clients widget
    Then the My Clients widget mentions "Tamarind Deal"

  # Security: a client's own user is not an advisor
  Scenario: A plain investor has neither the widget nor the page
    Given the client "Kaveri Trust" has its own user "owner@kaveri.example"
    When "owner@kaveri.example" opens the dashboard and then My Clients
    Then there is no My Clients widget and the page is refused
