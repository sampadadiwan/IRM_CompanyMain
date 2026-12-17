# Support Assistant plan: Distributions (docs/modules/ai/support_assistant_plans/distributions.md § 7) — the units a
# distribution payment redeemed, or why there are none (DistributionReview::MissingUnits).
#
# The "no units" reasons (E33–E36, E37, E39 and H11) are the unit engine's own (D-G3: DefaultUnitAllocationEngine
# #distribution_skip_reasons, which saves nothing); the answer says they are read from the stored figures only.
# A completed payment whose unit type has no price in the distribution is skipped, not redeemed for 0 units (D-G5).
# Units that exist (H10, E38) are read from the fund units themselves.
# Redeem Units is run through DefaultUnitAllocationEngine, the code the button runs.
#
# Distribution 2: Ravi Shah (GA-1, 40%) gets a face value for redemption of ₹16,00,000, at a unit price of ₹100 for Class A.
@support_assistant @ai @capital_distribution_answers
Feature: Support Assistant answers about the units a distribution redeemed

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And the entity's capital distribution journeys are seeded
    And Golden Angels Fund I has the folios:
      | folio | investor  | committed | close       | unit_type | currency | kyc      |
      | GA-1  | Ravi Shah | 4000000   | First Close | Class A   |          | verified |
      | GA-3  | Ankit Das | 3500000   | First Close | Class B   |          | verified |
      | GA-4  | Bina Shah | 2500000   | First Close |           |          | verified |

  # H10 — Happy path: Ravi's payment is completed and Redeem Units has run: his units, and what they were worked out from
  Scenario: Units redeemed
    Given the distribution "Distribution 2" of "prices=Class A:100|Class B:100" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And Redeem Units was run on the distribution "Distribution 2"
    And the model will ask why "Ravi" has no units redeemed in "Distribution 2"
    And the model will answer "Ravi Shah redeemed 16,000 Class A units at ₹100.00."
    When Meera asks the Support Assistant "How many units did Ravi redeem?"
    Then the Support Assistant answers "16,000 Class A units"
    And the units redeemed are "-16000" "Class A" at "100" rupees on "2026-12-15"
    And the units worked out as "Face value for redemption with fees ₹1,600,000.00 ÷ ₹100.00 for unit type Class A"

  # H11 — Happy path: Ravi's payment is not marked completed: units are redeemed for completed payments only
  Scenario: Payment not completed
    Given the distribution "Distribution 2" of "prices=Class A:100|Class B:100" was made
    And the model will ask why "Ravi" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "Why weren't Ravi's units redeemed?"
    Then no units are redeemed because "Payment not completed"
    And the units answer tells Meera to "Mark the payment completed, then press Redeem Units on the distribution"
    And the units answer says the reasons are read from stored figures only

  # E33 — Edge case: income only: no face value for redemption, nothing to redeem
  Scenario: Income only
    Given the distribution "Distribution 2" of "fvr=0;prices=Class A:100|Class B:100" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And the model will ask why "Ravi" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "Why no units redeemed for Ravi?"
    Then no units are redeemed because "No payment amount"
    And the units answer tells Meera to "has no face value for redemption"

  # E34 — Edge case: the distribution has no unit prices
  Scenario: No unit prices
    Given the distribution "Distribution 2" of "income=10000000" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And the model will ask why "Ravi" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "Why no units?"
    Then no units are redeemed because "No unit prices in distribution"
    And the units answer tells Meera to "Edit the distribution to add unit prices, then press Redeem Units"

  # E35 — Edge case: Bina's commitment has no unit type
  Scenario: No unit type on the commitment
    Given the distribution "Distribution 2" of "prices=Class A:100|Class B:100" was made
    And the payments of "GA-4" in "Distribution 2" are marked completed
    And the model will ask why "Bina" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "Why no units?"
    Then no units are redeemed because "No unit type in commitment"
    And the units answer tells Meera to "Set the unit type on the investor's commitment"

  # E36 — Edge case: the fund has no unit types at all
  Scenario: Fund without unit types
    Given the distribution "Distribution 2" of "prices=Class A:100|Class B:100" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And Golden Angels Fund I has no unit types
    And the model will ask why "Ravi" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "Why no units?"
    Then no units are redeemed because "The fund has no unit types"
    And the units answer tells Meera to "Add unit types to the fund"

  # E37 — Edge case: prices exist, but none for Ankit's unit type: the engine skips him with a reason (D-G5; it used to save 0 units),
  # so the answer is the reasons path and names the type
  Scenario: Zero units
    Given the distribution "Distribution 2" of "prices=Class A:100" was made
    And the payments of "GA-3" in "Distribution 2" are marked completed
    And Redeem Units was run on the distribution "Distribution 2"
    And the model will ask why "Ankit" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "Why 0 units redeemed for Ankit?"
    Then no units are redeemed because "No price for unit type Class B in the distribution"
    And the units answer says "Class B"
    And the units answer tells Meera to "add a price for this unit type"
    # B2 decision 11 — Redeem Units saved no 0-unit row for Ankit's folio (the old behaviour)
    And no fund unit was saved for the payments of "GA-3" in "Distribution 2"

  # E38 — Edge case: an evergreen settlement: the dealing date's fill is the working, not amount ÷ price
  Scenario: Evergreen units
    Given the distribution "Distribution 2" of "prices=Class A:100|Class B:100" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And "GA-1" redeemed 120 "Class A" units in "Distribution 2" through a dealing date fill at "100" rupees a unit
    And the model will ask why "Ravi" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "How many units did Ravi redeem?"
    Then the units redeemed are "-120" "Class A" at "100" rupees on "2026-12-15"
    And the units worked out as "From the dealing date's fill: 120 units of unit type Class A at the dealing NAV of ₹100.00"

  # E39 — Edge case: nothing stored stands in the way: Redeem Units has simply not been run
  Scenario: Nothing blocks it
    Given the distribution "Distribution 2" of "prices=Class A:100|Class B:100" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And the model will ask why "Ravi" has no units redeemed in "Distribution 2"
    When Meera asks the Support Assistant "Why no units redeemed for Ravi?"
    Then no units are redeemed and nothing stored stands in the way
    And the units answer says "Press Redeem Units on the distribution"
