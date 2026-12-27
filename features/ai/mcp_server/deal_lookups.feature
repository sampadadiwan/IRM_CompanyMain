# A deal's pipeline as Jarvis, the Support Assistant and /mcp read it: totals worked out on the server with declined investors kept apart, who is
# quiet and late, who can see the deal, and what is never returned. Called over /mcp as an external client calls it; no model is involved.
@api @ai
Feature: Deal lookups

  Background:
    Given there is a user "first_name=Meera;last_name=Iyer" for an entity "entity_type=Investment Fund;name=Golden Angels;currency=INR"
    And the user has the company_admin role
    And the user's entity has MCP enabled
    And the user has an MCP access token
    And Blue Peak, another firm, has the investor "Zoya Khan" and the formula "Blue Fee"
    And "Golden Angels" has the deal "Monsoon" with a target of "40,00,00,000"
    And the deal "Monsoon" has the steps "NDA Signed, Due diligence, Closing"
    And the deal "Monsoon" treats 7 idle days as stuck
    And the deal "Monsoon" began 30 days ago
    And "Bharat Trust" is Active in the deal "Monsoon" with new shares of "15,00,00,000", existing shares of "2,00,00,000" and last contact 24 days ago
    And "Silverline" is Pending in the deal "Monsoon" with new shares of "10,00,00,000", existing shares of "0" and last contact 2 days ago
    And "Vridhi" is Declined in the deal "Monsoon" with new shares of "8,00,00,000", existing shares of "0" and last contact 24 days ago

  # The main answer: 25 crore of 40, with 10 of it pending. Vridhi's 8 crore is in none of these
  Scenario: Interest against the target
    When the MCP client asks "list_deal_pipeline" about the deal "Monsoon" with '{"who": "still_in"}'
    Then the tool result lists 2 rows
    And the deal summary says:
      | target                             | ₹400,000,000.00 |
      | investors_still_in                 | 2               |
      | new_shares_still_in                | ₹250,000,000.00 |
      | new_shares_pending                 | ₹100,000,000.00 |
      | existing_shares_still_in           | ₹20,000,000.00  |
      | still_to_find                      | ₹150,000,000.00 |
      | still_to_find_if_pending_drop_out  | ₹250,000,000.00 |
      | new_shares_declined                | ₹80,000,000.00  |
      | committed_active_on_the_page       | ₹170,000,000.00 |
    When the MCP client asks "list_deal_pipeline" about the deal "Monsoon" with '{"aggregate": "sum", "aggregate_field": "primary_amount"}'
    Then the tool result names "₹250,000,000.00"
    And Jarvis never adds up the amounts of "list_deal_pipeline"

  # The trap: Vridhi was last spoken to 24 days ago and its steps are past their dates, but it declined
  Scenario: A declined investor is never stuck or late
    When the MCP client asks "list_deal_pipeline" about the deal "Monsoon" with '{}'
    Then only "Bharat Trust" is stagnant
    When the MCP client asks "list_deal_steps" about the deal "Monsoon" with '{"late_only": true}'
    Then the tool result names "Bharat Trust"
    And the tool result names '"days_late":23'
    And the tool result does not name "Vridhi"

  Scenario: The decline reason is returned, never the comment
    Given "Vridhi" declined the deal "Monsoon" for "Valuation too high", adding "Would look again at a fifth lower"
    When the MCP client asks "list_deal_pipeline" about the deal "Monsoon" with '{"who": "declined"}'
    Then the tool result names '"decline_reason":"Valuation too high"'
    And the tool result does not name "a fifth lower"

  # The same people Bulk Nudge would write to, without an email address
  Scenario: Who can see the deal, and whom a nudge would reach
    Given "Bharat Trust" has the user "bharat@example.com", who was given access to the deal "Monsoon"
    And "Kiran Rao" is a Golden Angels employee
    When the MCP client asks "list_deal_pipeline" about the deal "Monsoon" with '{"view": "access"}'
    Then a nudge on the deal "Monsoon" would reach only "Bharat Trust", as Bulk Nudge says
    And the tool result names '"staff_who_cannot_open":["Kiran Rao"]'
    And the tool result does not name "bharat@example.com"

  Scenario: One investor's row is enough, and never another firm's
    When the MCP client asks "list_deal_pipeline" about the pipeline row of "Silverline"
    Then the tool result lists 1 rows
    And the tool result does not name "Bharat Trust"
    Given "Blue Peak" has the deal "Blue Deal" with a target of "10,00,00,000"
    And the deal "Blue Deal" has the steps "Teaser"
    And "Zoya Khan" is at "Teaser" on the deal "Blue Deal", last contacted 2 days ago
    When the MCP client asks "list_deal_pipeline" about the pipeline row of "Zoya Khan"
    Then the tool result is an error naming "not found or no access"
    And the tool result does not name "Blue Deal"

  Scenario: An investor is not offered the pipeline
    Given "Bharat Trust" has the user "bharat@example.com", who was given access to the deal "Monsoon"
    Then "bharat@example.com" is not offered "list_deal_pipeline, list_deal_steps"
