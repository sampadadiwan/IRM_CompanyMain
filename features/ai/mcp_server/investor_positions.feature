@ai
Feature: Where investors stand: one across the funds, all of them side by side, and holdings that changed hands
  As a fund manager asking Jarvis about an investor
  I want what it owes, what it got back and what it is worth added up for me, with nothing mixed that should be apart
  So that I can go into a meeting with the right figure

  Background:
    Given there is a user "first_name=Meera" for an entity "entity_type=Investment Fund;name=Acme FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund P" in INR
    And the firm has the fund "Fund Q" in INR
    And the positions lookup has "Vridhi Insurance" committed 1000 to "Fund P"

  # The main answer, and its traps: an unapproved call is owed by nobody, a distribution not paid is not money back, and worth has its day
  Scenario: Where does Vridhi stand with us
    Given the positions lookup has "Vridhi Insurance" in "Fund P" called for 400 with 300 paid, due 10 days ago
    And the positions lookup has "Vridhi Insurance" in "Fund P" on a call for 100 that is not approved
    And the positions lookup has "Vridhi Insurance" in "Fund P" given back 50 paid and 20 not paid yet
    And the positions lookup has "Vridhi Insurance" in "Fund P" valued at 450 with carry 30 on "2024-03-31"
    When I call the investor_positions MCP tool with arguments '{"view": "one", "investor_name": "vridhi"}'
    Then the positions lookup's row for "Vridhi Insurance" should have:
      | called                       | ₹400.00    |
      | called_not_approved          | ₹100.00    |
      | paid                         | ₹300.00    |
      | overdue                      | ₹100.00    |
      | undrawn                      | ₹500.00    |
      | received_back                | ₹50.00     |
      | distributed_not_paid         | ₹20.00     |
      | worth                        | ₹450.00    |
      | worth_as_of                  | 2024-03-31 |
      | estimated_carry_not_taken_off | ₹30.00    |

  # Some firms keep the value for each company: the last company's, often 0, is not the investor's whole portfolio
  Scenario: The value is kept for each company
    Given the positions lookup has "Vridhi Insurance" in "Fund P" with the companies valued at "300, 1200, 0" on "2024-03-31"
    When I call the investor_positions MCP tool with arguments '{"view": "one", "investor_name": "vridhi"}'
    Then the positions lookup's row for "Vridhi Insurance" should have:
      | worth | ₹1,500.00 |

  Scenario: The value is kept for each company and once for all of them
    Given the positions lookup has "Vridhi Insurance" in "Fund P" with the companies valued at "300, 1200, 0" on "2024-03-31"
    And the positions lookup has "Vridhi Insurance" in "Fund P" valued at 1500 with carry 0 on "2024-03-31"
    When I call the investor_positions MCP tool with arguments '{"view": "one", "investor_name": "vridhi"}'
    Then the positions lookup's row for "Vridhi Insurance" should have:
      | worth | ₹1,500.00 |

  # Two answers to one question: neither is given
  Scenario: The value for all companies is not that of each added up
    Given the positions lookup has "Vridhi Insurance" in "Fund P" with the companies valued at "300, 1200, 0" on "2024-03-31"
    And the positions lookup has "Vridhi Insurance" in "Fund P" valued at 900 with carry 0 on "2024-03-31"
    When I call the investor_positions MCP tool with arguments '{"view": "one", "investor_name": "vridhi"}'
    Then the positions lookup's row for "Vridhi Insurance" should have:
      | worth | nothing |
    And the MCP payload should include "the amounts differ"

  # Paid in full and never marked approved: "called 0" would be wrong
  Scenario: Money was paid on a call that is not marked approved
    Given the positions lookup has "Vridhi Insurance" in "Fund P" with 400 paid on a call that is not approved
    When I call the investor_positions MCP tool with arguments '{"view": "one", "investor_name": "vridhi"}'
    Then the positions lookup's row for "Vridhi Insurance" should have:
      | called                           | nothing |
      | called_not_approved              | ₹400.00 |
      | undrawn_until_calls_are_approved | nothing |
    And the MCP payload should include "not marked approved in CapHive, although ₹400.00 has been paid"

  # No account entries: never a guess from what was paid in
  Scenario: What it is worth is not known without account entries
    When I call the investor_positions MCP tool with arguments '{"view": "one", "investor_name": "Vridhi"}'
    Then the positions lookup's row for "Vridhi Insurance" should have:
      | worth      | nothing |
      | up_or_down | nothing |
      | overdue    | ₹0.00   |
    And the MCP payload should include "What it is worth is not known"

  # Two investors fit: a figure for either would be a guess
  Scenario: A name that fits two investors gives both names and no figure
    Given the positions lookup has "Vridhi Pension" committed 500 to "Fund P"
    When I call the investor_positions MCP tool with arguments '{"view": "one", "investor_name": "Vridhi"}'
    Then the MCP payload should include "Vridhi Insurance; Vridhi Pension"
    And the MCP payload should not include "₹"

  # Shares are of everybody in the fund, also when only some are listed
  Scenario: Who is in Fund P and has not come into Fund Q
    Given the positions lookup has "Ganga Endowment" committed 600 to "Fund P"
    And the positions lookup has "Iyer Family Office" committed 400 to "Fund P"
    And the positions lookup has "Vridhi Insurance" committed 800 to "Fund Q"
    When I call the investor_positions MCP tool with arguments '{"view": "compare", "fund_id": {{fund:Fund P}}, "not_in_fund_id": {{fund:Fund Q}}}'
    Then the positions lookup should list exactly "Ganga Endowment, Iyer Family Office"
    And the positions lookup's row for "Iyer Family Office" should have:
      | share_percent         | 20.0      |
      | running_amount        | ₹1,000.00 |
      | running_share_percent | 50.0      |

  # The transfer copied the seller's payment to the buyer's folio: the buyer never made it. The typed reason stays where it was typed
  Scenario: Who sold its stake, and who raised its commitment
    Given the positions lookup has half of "Vridhi Insurance" in "Fund P" sold to "Nilgiri Holdings" after 200 was paid
    And the positions lookup has the commitment of "Vridhi Insurance" in "Fund P" raised by 100 because "Their chairman fell out with the bank"
    When I call the investor_positions MCP tool with arguments '{"view": "changes"}'
    Then the positions lookup's row for "Nilgiri Holdings" should have:
      | seller                | Vridhi Insurance |
      | percent_transferred   | 50               |
      | price_per_unit        | ₹50.00           |
      | sale_amount           | ₹500.00          |
      | payments_moved        | ₹100.00          |
      | paid_by_seller_itself | ₹200.00          |
      | paid_by_buyer_itself  | ₹0.00            |
    And the positions lookup's row for "Vridhi Insurance" should have:
      | change        | commitment raised |
      | commitment_to | ₹1,100.00         |
    And the MCP payload should not include "chairman"

  # A sale on the valuation day itself: the seller still held its 20 units, so one was worth 50, and not 100
  Scenario: The price against our own value when the sale was on a valuation day
    Given the positions lookup has "Vridhi Insurance" in "Fund P" holding 20 units
    And the positions lookup has half of "Vridhi Insurance" in "Fund P" sold to "Nilgiri Holdings" after 200 was paid
    And the positions lookup has "Vridhi Insurance" in "Fund P" valued at 1000 on the day of the sale
    When I call the investor_positions MCP tool with arguments '{"view": "changes"}'
    Then the positions lookup's row for "Nilgiri Holdings" should have:
      | our_value_per_unit              | ₹50.00 |
      | price_against_our_value_percent | 0.0    |

  # Publishing a what-if takes the latest mark off the real rows: the stored return is still there, and the what-if is never given for it
  Scenario: Investors are ranked by their stored returns after a what-if was published
    Given the positions lookup has "Ganga Endowment" committed 600 to "Fund P"
    And the positions lookup has "Vridhi Insurance" in "Fund P" with a real return of 12 and a published what-if of 30
    And the positions lookup has "Ganga Endowment" in "Fund P" with a real return of 18 and a published what-if of 5
    When I call the investor_positions MCP tool with arguments '{"view": "compare", "fund_id": {{fund:Fund P}}, "sort": "return"}'
    Then the positions lookup should list exactly "Ganga Endowment, Vridhi Insurance"
    And the positions lookup's row for "Ganga Endowment" should have:
      | yearly_return | 18.0%  |
      | ranked_by     | return |

  # A rupee fund and a dollar fund are never added, but they are two funds
  Scenario: An investor in a rupee fund and a dollar fund is in several funds
    Given the firm has the fund "US Feeder" in USD
    And the positions lookup has "Vridhi Insurance" committed 300 to "US Feeder"
    And the positions lookup has "Ganga Endowment" committed 600 to "Fund P"
    When I call the investor_positions MCP tool with arguments '{"view": "compare", "only": "several_funds"}'
    Then the positions lookup should list exactly "Vridhi Insurance, Vridhi Insurance"
    And the MCP payload should include "Also in US Feeder (USD)"

  Scenario: Without a stored return nobody is ranked by it
    When I call the investor_positions MCP tool with arguments '{"view": "compare", "fund_id": {{fund:Fund P}}, "sort": "return"}'
    Then the MCP payload should include "cannot be ranked by return"
    And the MCP payload should not include "Vridhi"

  # A share of one fund must not pass for a share of the firm
  Scenario: Somebody who sees one fund is told that the shares are of that fund
    Given the positions lookup has "Ganga Endowment" committed 600 to "Fund Q"
    And the user can open only the fund "Fund P"
    When I call the investor_positions MCP tool with arguments '{"view": "compare"}'
    Then the positions lookup should list exactly "Vridhi Insurance"
    And the MCP payload should include "Only the funds you can see (Fund P), not the whole firm"
    And the MCP payload should not include "Ganga"

  Scenario: Another firm's investors are never shown, and investors never get the lookup
    Given the positions lookup has another firm with "Rival Pension" committed
    When I call the investor_positions MCP tool with arguments '{"view": "compare"}'
    Then the positions lookup should list exactly "Vridhi Insurance"
    And the MCP payload should not include "Rival"
    And the positions lookup should be offered to the fund's staff and not to its investors
