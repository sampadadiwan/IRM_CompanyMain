@ai
Feature: How our funds are doing for their investors, and what to check before saying so
  As a fund manager asking Jarvis or the Support Assistant
  I want the stored returns with what they leave out, investor by investor
  So that I never quote a what-if, a return before carry as the investors' own, or a figure with a doubtful payment in it

  # fund_performance. The ratios and their workings are written directly: every scenario is about what the lookup says of them, and to whom.
  # The IRR service is stubbed to answer 14%.

  Background:
    Given there is a user "first_name=Asha" for an entity "entity_type=Investment Fund;name=Returns FM;currency=INR"
    And the user has the company_admin role
    And the firm has the fund "Fund R" in INR
    And the returns lookup's IRR service always answers 14 percent
    And the returns lookup has stored for "Fund R" on "2025-09-30" an IRR of 17.11 with 1000 paid in, 200 given back and 1200 held
    And the returns lookup has stored for the investor "Nilgiri LP" of "Fund R" an IRR of 21.5 with 400 paid in, 80 given back and 600 held
    And the returns lookup has stored for the investor "Vridhi LP" of "Fund R" an IRR of -3.2 with 600 paid in, 0 given back and 540 held

  # Main answer: the stored figures, the money behind them, and that carry is not taken off
  Scenario: How is the fund doing, and is that after carry
    Given the returns lookup's "Fund R" has built up 100 of carry by "2025-09-30"
    When I call the fund_performance MCP tool with arguments '{"fund_ids": [{{fund:Fund R}}]}'
    Then the returns lookup should give "Fund R" these figures:
      | as_of                     | 2025-09-30 |
      | irr_percent               | 17.11      |
      | multiple                  | 1.4        |
      | irr_after_carry_percent   | 14.0       |
      | multiple_after_carry      | 1.3        |
      | above_or_below_paid_in    | ₹400.00    |
    And the MCP payload should include "before carry"

  # Trap: a published what-if takes the "latest" mark off the real rows. The real date is still the answer
  Scenario: A saved what-if is never the fund's return
    Given the returns lookup's "Fund R" has a published what-if for "2027-07-27" with a multiple of 1.48
    When I call the fund_performance MCP tool with arguments '{"fund_ids": [{{fund:Fund R}}]}'
    Then the returns lookup should give "Fund R" these figures:
      | as_of    | 2025-09-30 |
      | multiple | 1.4        |
    And the MCP payload should not include "1.48"
    When I call the list_fund_ratios MCP tool with arguments '{"fund_ids": [{{fund:Fund R}}], "scope": "latest"}'
    Then the MCP payload should include "A saved what-if, not the fund's actual figure. The real figures are for 2025-09-30"

  # Investors ranked, with the reason: the share of the money against the share of the companies
  Scenario: Which investors have the best return, and who is below what they paid in
    When I call the fund_performance MCP tool with arguments '{"view": "investors", "fund_ids": [{{fund:Fund R}}]}'
    Then the returns lookup should rank "Nilgiri LP, Vridhi LP"
    And the MCP payload should include "\"share_of_paid_in_percent\":40.0,\"share_of_value_percent\":50.0"
    When I call the fund_performance MCP tool with arguments '{"view": "investors", "below_paid_in": true}'
    Then the returns lookup should rank "Vridhi LP"

  # Trap: "the best investor" of two funds when only one has the figures. The other is named, with the dates that have them
  Scenario: A fund with no investor returns is named with the reason
    Given the firm has the fund "Fund S" in INR
    And the returns lookup has stored for "Fund S" on "2025-06-30" an IRR of 9.5 with 1000 paid in, 0 given back and 1100 held
    And the returns lookup has stored for the investor "Ganga LP" of "Fund S" an IRR of 9.5 with 1000 paid in, 0 given back and 1100 held
    When I call the fund_performance MCP tool with arguments '{"view": "investors", "as_of": "2025-09-30"}'
    Then the returns lookup should say why "Fund S" is left out: "No returns are stored for 2025-09-30. The nearest dates are 2025-06-30"
    When I call the fund_performance MCP tool with arguments '{"view": "investors", "as_of": "2025-07-31"}'
    Then the MCP payload should include "Fund R: No returns are stored for 2025-07-31. The nearest dates are 2025-09-30"
    And the MCP payload should include "Fund S: No returns are stored for 2025-07-31. The nearest dates are 2025-06-30"
    # Returns run for the fund only, without its investors
    Given the returns lookup has stored for "Fund S" on "2025-09-30" an IRR of 10.5 with 1000 paid in, 0 given back and 1150 held
    When I call the fund_performance MCP tool with arguments '{"view": "investors"}'
    Then the returns lookup should say why "Fund S" is left out: "are stored for the fund but not for each investor. The nearest dates with them are 2025-06-30"

  # Trap: shares from a bridge note keep the day the note was bought. The money went in once, and turning it into shares is no gain or loss
  Scenario: A note turned into shares is not a second purchase, whichever dates are compared
    Given the returns lookup's "Fund R" bought a note for 300 on "2025-07-05" and turned it into shares on "2025-09-03"
    Then the returns lookup should count these purchases and conversions of "Fund R":
      | from       | to         | new money | out of the note | into the shares |
      | 2025-06-30 | 2025-09-30 | 300       | -300            | 300             |
      | 2025-06-30 | 2025-08-31 | 300       | 0               | 0               |
      | 2025-08-31 | 2025-09-30 | 0         | -300            | 300             |

  # Trap: a payment nobody marked completed is in the IRR. The check figure is never CapHive's own, and nothing is approved for sending
  Scenario: Are the returns fit to send
    Given the returns lookup has a payment of 50 to "Nilgiri LP" of "Fund R" on "2025-08-01" not marked completed
    When I call the fund_performance MCP tool with arguments '{"view": "investors", "fund_ids": [{{fund:Fund R}}]}'
    Then the MCP payload should include "With it left out the IRR would be 14.0%: a check worked out now, not a CapHive figure"
    When I call the fund_performance MCP tool with arguments '{"view": "readiness", "fund_ids": [{{fund:Fund R}}]}'
    Then the MCP payload should include "Payments not marked completed"
    And the MCP payload should include "Fund ratios is switched off for investors"
    And the MCP payload should not include "can be sent"

  # A date nobody has run: nothing is worked out for it
  Scenario: Work out a quarter that has no ratios
    When I call the fund_performance MCP tool with arguments '{"view": "readiness", "fund_ids": [{{fund:Fund R}}], "as_of": "2025-12-31"}'
    Then the MCP payload should include "No returns are stored for 2025-12-31. The latest stored are for 2025-09-30"
    And the MCP payload should not include "17.11"

  # Another firm's fund reads as missing, and an investor is never offered the lookup
  Scenario: Whose returns are never shown
    Given another firm has the fund "Rival Fund" holding "Rival Co" worth 9999
    When I ask the returns lookup about the other firm's fund
    Then the MCP payload should include "not found"
    And the MCP payload should not include "Rival"
    And the returns lookup should not be offered to an investor
