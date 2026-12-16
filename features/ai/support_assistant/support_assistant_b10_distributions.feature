# Batch B10 of the real-model check (docs/modules/ai/support_assistant_real_model_check.md "Issues found"): what the
# lookups return so a real model cannot misread them. Scripted model; each scenario names its issue.
#   B10-4 preview order   B10-5 payment filter by distribution   B10-6 empty fields
# Distribution 2 is shared by Ravi Shah (GA-1, 40%), Ankit Das (GA-3, 35%) and Kiran Rao (GA-4, 25%).
@support_assistant @ai @capital_distribution_answers
Feature: Support Assistant distribution lookups state their order and filters

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And one US dollar is "80" rupees on "2026-11-01"
    And one rupee is "0.012" US dollars on "2026-12-15"
    And Golden Angels Fund I has the folios:
      | folio | investor  | committed | close       | unit_type | currency | kyc      |
      | GA-1  | Ravi Shah | 4000000   | First Close | Class A   |          | verified |
      | GA-3  | Ankit Das | 3500000   | First Close | Class A   |          | verified |
      | GA-4  | Kiran Rao | 31250     | First Close | Class A   | USD      | verified |

  # B10-4 — the preview lists the largest share first, so "top 2" is the first two
  Scenario: Preview lists the largest share first
    Given the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_on": "Commitment Percentage", "distribution_date": "2026-12-15"}
      """
    And the model will answer "Largest first: Ravi Shah, then Ankit Das."
    When Meera asks the Support Assistant "Who are the top 2 if we distribute ₹1 Cr?"
    Then the distribution preview lists the folios in the order "GA-1, GA-3, GA-4"
    And the distribution preview shares with 3 investors

  # B10-5 — one distribution's payments by capital_distribution_ids; a same-day second distribution is not mixed in
  Scenario: Payments of one distribution only
    Given the distribution "Distribution 2" of "income=10000000;fvr=4000000" was made
    And the distribution "Distribution 3" of "income=2000000;fvr=0" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And the model will list the payments of "Distribution 2" with:
      """
      {"limit": 50}
      """
    And the model will answer "Distribution 2 has 3 payments."
    When Meera asks the Support Assistant "Payments of Distribution 2?"
    Then the payment list holds 3 payments, all of "Distribution 2"

  # B10-5 — completed filter together with the distribution
  Scenario: Completed payments of one distribution
    Given the distribution "Distribution 2" of "income=10000000;fvr=4000000" was made
    And the distribution "Distribution 3" of "income=2000000;fvr=0" was made
    And the payments of "GA-1" in "Distribution 2" are marked completed
    And the payments of "GA-3" in "Distribution 3" are marked completed
    And the model will list the payments of "Distribution 2" with:
      """
      {"query": {"completed_true": 1}, "limit": 50}
      """
    And the model will answer "One payment is completed."
    When Meera asks the Support Assistant "How many payments of Distribution 2 are completed?"
    Then the payment list holds 1 payments, all of "Distribution 2"
    And the payment list holds only completed payments

  # B10-6 — the payment explanation gives a ready sentence for how it was made and no empty value
  Scenario: A payment explanation has no empty mode wording
    Given the distribution "Distribution 2" of "income=10000000;fvr=4000000" was made
    And the model will explain the payment of "Ravi" in "Distribution 2"
    And the model will answer "Ravi Shah's payment was shared by his percentage."
    When Meera asks the Support Assistant "Why does Ravi get this amount?"
    Then the explanation of the payment has no empty value
    And the lookup "explain_distribution_payment" has "how_made" saying "shared its totals by the investor's percentage"
