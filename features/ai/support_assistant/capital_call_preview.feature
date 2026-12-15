# add-support-assistant-capital-calls — a call before it is made: who would pay what, who is capped or left out, and
# what would stop the notices later. Worked out by CapitalCallAllocation on an unsaved call, as the New Capital Call
# form's preview does (CallReview::Preview); nothing is saved.
# Worked examples: openspec/changes/add-support-assistant-capital-calls/business-rules.md § 5
#
# Ravi Shah (GA-1) has ₹45,80,000 of his ₹50,00,000 already called: a 10% call would cut his ₹5,00,000 share by ₹80,000.
@support_assistant @ai @capital_call_answers
Feature: Support Assistant previews a capital call

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And Golden Angels Fund I has the folios:
      | folio | investor   | committed | close        | unit_type | currency | kyc        |
      | GA-1  | Ravi Shah  | 5000000   | First Close  | Class B   |          | verified   |
      | GA-2  | Priya Nair | 2000000   | Second Close | Class A   |          | verified   |
      | GA-3  | Ankit Das  | 1000000   | First Close  | Class A   |          | unverified |
      | GA-4  | Sara Iqbal | 1000000   | First Close  | Class A   |          | verified   |
      | GA-7  | Arun Mehta | 1000000   | First Close  | Class A   |          | verified   |
    And "GA-1" was called "4580000" rupees in an earlier call

  # H10 — Happy path: the capped investor is found before the call is made, and the cut is spread over the others
  Scenario: Capped investor found before the call
    Given the model will preview a call with:
      """
      {"percentage": 10, "fund_closes": ["First Close"], "call_date": "2026-12-01", "cover_shortfall": true}
      """
    And the model will answer "Ravi Shah would be capped by ₹80,000; the others make it up."
    When Meera asks the Support Assistant "If we call 10% of First Close on 1 Dec, who is capped?"
    Then the Support Assistant answers "Ravi Shah would be capped by ₹80,000"
    And the preview calls 4 investors for "800000" rupees
    And the preview caps "Ravi Shah" by "80000" rupees
    And the preview is not short

  # H11 — Happy path: what would stop the notices: an unverified KYC, and no call notice template on the fund
  Scenario: Warnings before the call
    Given the model will preview a call with:
      """
      {"percentage": 10, "fund_closes": ["First Close"], "call_date": "2026-12-01"}
      """
    When Meera asks the Support Assistant "If we call 10% of First Close, will anything go wrong?"
    Then the preview warns "1 investor has no verified KYC" naming "Ankit Das"
    And the preview warns "The fund has no call notice template"

  # E38 — Edge case: cover shortfall off: the cut is not collected from anyone
  Scenario: Shortfall not covered
    Given the model will preview a call with:
      """
      {"percentage": 10, "fund_closes": ["First Close"], "call_date": "2026-12-01", "cover_shortfall": false}
      """
    When Meera asks the Support Assistant "If we call 10% without covering the shortfall?"
    Then the preview caps "Ravi Shah" by "80000" rupees
    And the preview is short "80000" rupees for "capped"
    And the preview calls 4 investors for "720000" rupees

  # E39 — Edge case: Sara left out; her ₹1,00,000 is spread over the others
  Scenario: Excluded in the preview
    Given the model will preview a call with:
      """
      {"percentage": 10, "fund_closes": ["First Close"], "call_date": "2026-12-01", "excluded_folio_ids": ["GA-4"], "cover_shortfall": true}
      """
    When Meera asks the Support Assistant "If we call 10% and leave Sara out?"
    Then the preview leaves out "Sara Iqbal" whose share was "100000" rupees
    And the preview calls 3 investors for "800000" rupees

  # E40 — Edge case: an Upload call takes its amounts from its sheet
  Scenario: Upload basis
    Given the model will preview a call with:
      """
      {"call_basis": "Upload", "call_date": "2026-12-01"}
      """
    When Meera asks the Support Assistant "Preview an upload call"
    Then the lookup "preview_capital_call" returned "cannot be previewed"

  # E41 — Edge case: a dollar folio with no rate on the day: the reason, and no amounts
  Scenario: Missing exchange rate
    Given "Kiran Rao" holds the dollar folio "GA-5" of "20000" dollars in "First Close", at "83" rupees a dollar from "2026-11-01"
    And the model will preview a call with:
      """
      {"percentage": 10, "fund_closes": ["First Close"], "call_date": "2026-10-01"}
      """
    When Meera asks the Support Assistant "If we call 10% on 1 Oct?"
    Then the lookup "preview_capital_call" returned "missing_rate"
    And the preview gives no amounts

  # E42 — Edge case: an amount to be called, shared by each folio's investable capital percentage
  Scenario: Amount basis
    Given the investable capital percentages are "GA-3=25, GA-4=25, GA-7=50"
    And the model will preview a call with:
      """
      {"call_basis": "Investable Capital Percentage", "amount": 400000, "fund_closes": ["First Close"], "call_date": "2026-12-01", "cover_shortfall": true}
      """
    When Meera asks the Support Assistant "If we call ₹4,00,000 by investable capital?"
    Then the preview calls 3 investors for "400000" rupees

  # E43 — Edge case: a percentage the form would refuse is refused
  Scenario: Bad percentage
    Given the model will preview a call with:
      """
      {"percentage": 150, "fund_closes": ["First Close"]}
      """
    When Meera asks the Support Assistant "If we call 150%?"
    Then the lookup "preview_capital_call" returned "percentage must be more than 0 and at most 100"

  # B9 review 2 — a figure that is not a plain number is refused, not read as its leading digits ("12abc" is not 12);
  # review 4 — a huge exponent ("1e99999999") is refused before rounding to cents can hang the thread
  Scenario Outline: A non-numeric figure
    Given the model will preview a call with:
      """
      {"<field>": "<value>", "fund_closes": ["First Close"]<extra>}
      """
    When Meera asks the Support Assistant "Preview a call"
    Then the lookup "preview_capital_call" returned "<field> must be a number"

    Examples:
      | field      | value    | extra                                       |
      | percentage | 12abc    |                                             |
      | amount     | 1,00,000 | , "call_basis": "Investable Capital Percentage" |
      | amount     | 1e99999999 | , "call_basis": "Investable Capital Percentage" |

  # Strictly numeric forms are still read: a percentage may carry "%", an amount may be 1e6 or 1_000
  Scenario Outline: A strictly numeric figure is accepted
    Given the model will preview a call with:
      """
      {"<field>": "<value>", "fund_closes": ["First Close"]<extra>}
      """
    When Meera asks the Support Assistant "Preview a call"
    Then the lookup "preview_capital_call" did not return "must be a number"

    Examples:
      | field      | value | extra                                       |
      | percentage | 50%   |                                             |
      | percentage | 1e1   |                                             |
      | amount     | 1_000 | , "call_basis": "Investable Capital Percentage" |

  # E44 — Edge case: the preview saves nothing, within its query budget
  Scenario: Preview saves nothing
    Given the model will preview a call with:
      """
      {"percentage": 10, "fund_closes": ["First Close"], "call_date": "2026-12-01", "cover_shortfall": true}
      """
    When the counts of calls, remittances, documents and audits are noted
    And Meera asks the Support Assistant "If we call 10% of First Close, who is capped?"
    Then no call, remittance, document or audit was added
    And previewing "10" percent takes at most 25 queries

  # X7 — Not allowed: a colleague who may see calls but not create them gets no amounts
  Scenario: Preview without create access
    Given Arjun Rao of Golden Angels may view but not create capital calls
    And the model will preview a call with:
      """
      {"percentage": 10, "fund_closes": ["First Close"]}
      """
    When Arjun asks the Support Assistant "If we call 10%, who is capped?"
    Then the lookup "preview_capital_call" returned "not found or no access"
    And the lookup "preview_capital_call" did not return "Ravi Shah"

  # X8 — Not allowed: Blue Peak's fund reads as missing
  Scenario: Another firm's fund
    Given Blue Peak Capital has the fund "BP Fund I" with the call "BP Drawdown 1"
    And the model will preview a call with:
      """
      {"fund": "other", "percentage": 10}
      """
    When Meera asks the Support Assistant "If BP Fund I calls 10%?"
    Then the lookup "preview_capital_call" returned "not found or no access"
