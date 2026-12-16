# Batch B10 of the real-model check (docs/modules/ai/support_assistant_real_model_check.md "Issues found"): what the
# lookups return so a real model cannot misread them. Scripted model; each scenario names its issue.
#   B10-1 company vs holding IRR   B10-6 empty fields (distribution ones: support_assistant_b10_distributions.feature)
@support_assistant @ai @fund_performance_answers
Feature: Support Assistant lookups state their level, order and filters

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # B10-1 — a holding's IRR names the company's IRR of the same date, and says it is one holding
  Scenario: A holding IRR names the company IRR
    Given Golden Angels Fund I has the fund performance history
    And Golden Angels Fund I has a company IRR of "19.44" and a holding IRR of "25.3" on "2025-12-31"
    And the model will call "explain_fund_ratio" for the holding IRR row
    And the model will answer "25.3 % is one holding; the company as a whole is 19.44 %."
    When Meera asks the Support Assistant "Why is the IRR 25.3%?"
    Then the Support Assistant answers "one holding"
    And the lookup "explain_fund_ratio" has "ratio.level" saying "one holding:"
    And the lookup "explain_fund_ratio" has "ratio.same_date_at_other_level" saying "portfolio company (all its holdings in the fund)"
    And the lookup "explain_fund_ratio" has "ratio.same_date_at_other_level" saying "19.44 %"

  # B10-1 — and the company's IRR lists its holdings' figures
  Scenario: A company IRR lists its holdings
    Given Golden Angels Fund I has the fund performance history
    And Golden Angels Fund I has a company IRR of "19.44" and a holding IRR of "25.3" on "2025-12-31"
    And the model will call "explain_fund_ratio" for the company IRR row
    And the model will answer "19.44 % is the company as a whole."
    When Meera asks the Support Assistant "Why is the company IRR 19.44%?"
    Then the Support Assistant answers "company as a whole"
    And the lookup "explain_fund_ratio" has "ratio.level" of "portfolio company (all its holdings in the fund)"
    And the lookup "explain_fund_ratio" has "ratio.same_date_at_other_level" saying "25.3 %"

  # B10-1 — the records lookup carries the level too
  Scenario: The inputs lookup says the level
    Given Golden Angels Fund I has the fund performance history
    And Golden Angels Fund I has a company IRR of "19.44" and a holding IRR of "25.3" on "2025-12-31"
    And the model will call "list_ratio_inputs" for the holding IRR row
    And the model will answer "That is one holding's IRR."
    When Meera asks the Support Assistant "Show the records behind 25.3%"
    Then the lookup "list_ratio_inputs" has "ratio.level" saying "one holding:"
    And the lookup "list_ratio_inputs" has "ratio.same_date_at_other_level" saying "19.44 %"

  # B10-1 — a fund's own ratio has no other level to name
  Scenario: A fund ratio names no other level
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "explain_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31"}
      """
    And the model will answer "25.63 %."
    When Meera asks the Support Assistant "Why is our IRR 25.63%?"
    Then the lookup "explain_fund_ratio" has "ratio.level" of "fund"
    And the lookup "explain_fund_ratio" has no "ratio.same_date_at_other_level"

  # B10-6 — a matching ratio carries no empty fields for the model to read "()" from
  Scenario: A matching ratio has no empty fields
    Given Golden Angels Fund I has the fund performance history
    And the fund performance ratios were computed for "2025-12-31"
    And the model will call "explain_fund_ratio" for Golden Angels Fund I with:
      """
      {"name": "IRR", "end_date": "2025-12-31"}
      """
    And the model will answer "It matches."
    When Meera asks the Support Assistant "Is our IRR up to date?"
    Then the lookup "explain_fund_ratio" has "mode" of "rebuilt_matches"
    And the lookup "explain_fund_ratio" has no "changed_since"
    And the lookup "explain_fund_ratio" has no "stored_cash_flows_document"
    And the lookup "explain_fund_ratio" has no "what_to_do"

  # B10 review 3 — a scenario's projection is never set beside the recorded company figure
  Scenario: A scenario row names no other level
    Given Golden Angels Fund I has the fund performance history
    And Golden Angels Fund I has a company IRR of "19.44" and a holding IRR of "25.3" on "2025-12-31"
    And the holding IRR row belongs to the scenario "What if"
    And the model will call "explain_fund_ratio" for the holding IRR row
    And the model will answer "This is a scenario figure."
    When Meera asks the Support Assistant "Why is the IRR 25.3%?"
    Then the lookup "explain_fund_ratio" has "ratio.level" saying "one holding:"
    And the lookup "explain_fund_ratio" has no "ratio.same_date_at_other_level"
