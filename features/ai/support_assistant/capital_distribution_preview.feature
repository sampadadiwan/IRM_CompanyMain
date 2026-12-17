# Support Assistant plan: Distributions (docs/modules/ai/support_assistant_plans/distributions.md § 3.5, § 7) — a distribution
# before it is made: what each folio would get (DistributionReview::Preview). D-G2 (docs/modules/ai/support_assistant_engine_fixes.md):
# the preview calls CapitalDistribution#share_for, the one share rule the distribution job also uses, on an unsaved distribution.
# Nothing is saved.
#
# Ravi Shah (GA-1, 40%), Ankit Das (GA-3, 35%) and Kiran Rao (GA-4, 25%, a dollar folio) share income of ₹1,00,00,000.
@support_assistant @ai @capital_distribution_answers
Feature: Support Assistant previews a capital distribution

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And one US dollar is "80" rupees on "2026-11-01"
    And one rupee is "0.012" US dollars on "2026-12-15"
    And Golden Angels Fund I has the folios:
      | folio | investor  | committed | close       | unit_type | currency | kyc      |
      | GA-1  | Ravi Shah | 4000000   | First Close | Class A   |          | verified |
      | GA-3  | Ankit Das | 3500000   | First Close | Class A   |          | verified |
      | GA-4  | Kiran Rao | 31250     | First Close | Class A   | USD      | verified |

  # H12 — Happy path: the shares by commitment percentage, with the note that fee lines come later
  Scenario: Preview by commitment
    Given the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_on": "Commitment Percentage", "distribution_date": "2026-12-15"}
      """
    And the model will answer "Ravi Shah gets ₹40,00,000 (40%), Ankit ₹35,00,000, Kiran ₹25,00,000. Nothing is saved."
    When Meera asks the Support Assistant "If we distribute ₹1 Cr income by commitment?"
    Then the Support Assistant answers "Ravi Shah gets ₹40,00,000"
    And the distribution preview shares with 3 investors
    And the distribution preview gives "GA-1" an income of "4000000" rupees at "40" percent
    And the distribution preview gives "GA-3" an income of "3500000" rupees at "35" percent
    And the distribution preview gives "GA-4" an income of "2500000" rupees at "25" percent
    And the distribution preview says "Fee lines"
    And the distribution preview has no missing rate

  # D-G2 — the preview is the job's own arithmetic: the payments the distribution then makes hold the same amounts
  Scenario: The preview equals the payments the job makes
    Given the model will preview a distribution with:
      """
      {"income": 10000001.37, "face_value_for_redemption": 4000000.55, "reinvestment": 12345.67, "distribution_date": "2026-12-15"}
      """
    When Meera asks the Support Assistant "If we distribute ₹1 Cr by commitment?"
    And the distribution "Distribution 2" of "income=10000001.37;fvr=4000000.55;reinvestment=12345.67" was made
    Then the distribution preview equals the payments of "Distribution 2"

  # E40 — Edge case: ICP basis: the entry on or before the date is used; a folio with none takes its commitment percentage
  Scenario: ICP basis with a fallback
    Given the folios hold these ledger entries:
      | folio | name                          | amount | date       | entry_type         |
      | GA-1  | Investable Capital Percentage | 50     | 2026-11-30 | Investable Capital |
      | GA-3  | Investable Capital Percentage | 30     | 2026-11-30 | Investable Capital |
    And the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_on": "Investable Capital Percentage", "distribution_date": "2026-12-15"}
      """
    When Meera asks the Support Assistant "What would ICP give?"
    Then the distribution preview gives "GA-1" an income of "5000000" rupees at "50" percent
    And the distribution preview gives "GA-3" an income of "3000000" rupees at "30" percent
    And the distribution preview falls back to the commitment percentage for "Kiran Rao"
    And the distribution preview gives "GA-4" an income of "2500000" rupees at "25" percent

  # E40 — an entry dated after the distribution date is not used
  Scenario: ICP entry after the date
    Given the folios hold these ledger entries:
      | folio | name                          | amount | date       | entry_type         |
      | GA-1  | Investable Capital Percentage | 50     | 2026-12-30 | Investable Capital |
    And the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_on": "Investable Capital Percentage", "distribution_date": "2026-12-15"}
      """
    When Meera asks the Support Assistant "What would ICP give on 15 Dec?"
    Then the distribution preview gives "GA-1" an income of "4000000" rupees at "40" percent
    And the distribution preview falls back to the commitment percentage for "Ravi Shah"

  # E41 — Edge case: a dollar folio with no rate on the day: said, with the amounts still shown
  Scenario: Missing exchange rate
    Given the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_date": "2026-10-01"}
      """
    When Meera asks the Support Assistant "If we distribute on 1 Oct?"
    Then the distribution preview has a missing rate saying "no exchange rate from INR to USD"

  # B9 review 1 / OB-2 — the job checks every folio first and creates no payments when a rate is missing: the answer says
  # creating payments would stop, add the rate and create them again
  Scenario: Missing exchange rate says creating the payments would fail
    Given the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_date": "2026-10-01"}
      """
    When Meera asks the Support Assistant "Can we create the distribution on 1 Oct?"
    Then the distribution preview has a missing rate saying "would stop before any payment is made"
    And the distribution preview has a missing rate saying "checks again every hour for 7 days"

  # B10 review 2 — a folio with no currency set fails in the job like a missing rate, so the preview reports it too
  Scenario: A folio with no currency set is reported
    Given the folio "GA-3" has no folio currency
    And the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_date": "2026-12-15"}
      """
    When Meera asks the Support Assistant "Can we create the distribution?"
    Then the distribution preview has a missing rate saying "folio currency is not set for GA-3"

  # B9 review 3 — the job pays every folio, a zero share included: the count of folios with nothing is given
  Scenario: A folio with a zero share is counted
    Given the folios hold these ledger entries:
      | folio | name                          | amount | date       | entry_type         |
      | GA-1  | Investable Capital Percentage | 50     | 2026-11-30 | Investable Capital |
      | GA-3  | Investable Capital Percentage | 0      | 2026-11-30 | Investable Capital |
    And the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_on": "Investable Capital Percentage", "distribution_date": "2026-12-15"}
      """
    When Meera asks the Support Assistant "What would ICP give?"
    Then the distribution preview shares with 2 investors
    And the distribution preview has 1 folio with a zero share

  # B9 review 2 — a figure that is not a plain number is refused, not read as its leading digits ("12abc" is not 12);
  # review 4 — a huge exponent ("1e99999999") is refused before rounding to cents can hang the thread
  Scenario Outline: A non-numeric amount
    Given the model will preview a distribution with:
      """
      {"<field>": "<value>"}
      """
    When Meera asks the Support Assistant "Preview a distribution"
    Then the lookup "preview_capital_distribution" returned "<field> must be a number"
    And the lookup "preview_capital_distribution" did not return "Ravi Shah"

    Examples:
      | field                     | value   |
      | income                    | 12abc   |
      | face_value_for_redemption | 1,00,000 |
      | reinvestment              | ten     |
      | income                    | 1e99999999 |

  # Strictly numeric forms Ruby parses are still read: scientific notation and underscores
  Scenario Outline: A strictly numeric string is accepted
    Given the model will preview a distribution with:
      """
      {"income": "<value>"}
      """
    When Meera asks the Support Assistant "Preview a distribution"
    Then the lookup "preview_capital_distribution" did not return "must be a number"

    Examples:
      | value |
      | 1e6   |
      | 1_000 |

  # An Upload distribution takes its payments from its sheet
  Scenario: Upload basis
    Given the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_on": "Upload"}
      """
    When Meera asks the Support Assistant "Preview an upload distribution"
    Then the lookup "preview_capital_distribution" returned "cannot be previewed"

  # A distribution of nothing is refused, as the form would
  Scenario: No amount
    Given the model will preview a distribution with:
      """
      {"distribution_on": "Commitment Percentage"}
      """
    When Meera asks the Support Assistant "Preview a distribution"
    Then the lookup "preview_capital_distribution" returned "more than 0"

  # The preview saves nothing, within its query budget (Commitment Percentage: no per-folio read)
  Scenario: Preview saves nothing
    Given the model will preview a distribution with:
      """
      {"income": 10000000, "distribution_date": "2026-12-15"}
      """
    When the counts of distributions, payments, exchange rates, ledger entries and audits are noted
    And Meera asks the Support Assistant "If we distribute ₹1 Cr?"
    Then nothing was added to distributions, payments, exchange rates, ledger entries or audits
    And previewing a distribution of "10000000" rupees by commitment takes at most 25 queries

  # X6 — Not allowed: a colleague who may see distributions but not create them gets no amounts
  Scenario: Preview without create access
    Given Arjun Rao of Golden Angels may view but not create capital distributions
    And the model will preview a distribution with:
      """
      {"income": 10000000}
      """
    When Arjun asks the Support Assistant "If we distribute ₹1 Cr?"
    Then the lookup "preview_capital_distribution" returned "not found or no access"
    And the lookup "preview_capital_distribution" did not return "Ravi Shah"

  # X7 — Not allowed: Blue Peak's fund reads as missing
  Scenario: Another firm's fund
    Given Blue Peak Capital has the fund "BP Fund I" with the distribution "BP Distribution 1" and a payment for folio "BP-1"
    And the model will preview a distribution with:
      """
      {"fund": "other", "income": 10000000}
      """
    When Meera asks the Support Assistant "If BP Fund I distributes ₹1 Cr?"
    Then the lookup "preview_capital_distribution" returned "not found or no access"
