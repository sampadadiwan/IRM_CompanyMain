# add-jarvis-slow-brain phase 5 (checks) — a deep answer is parsed, its figures matched to the lookups it cites, its points judged by one
# no-tools call, and its Spoken script held to 3 sentences / 2 figures that are verified key figures. Worked examples:
# openspec/changes/add-jarvis-slow-brain/business-rules.md § 5 (H316, H317, E357–E366, X322, X324). The evidence call is a stub.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis deep answer checks

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And canned draft K1
    And the evidence check says every point is supported

  # H316 — Happy path: Kotak answer fully checked
  Scenario: Kotak answer checked
    When the answer checks run on the draft
    Then the key figure "Charged" is "verified"
    And the key figure "Charged" is sourced from "Ledger"
    And the key figure "Rate" is sourced from "Side letter"
    And the key figure "Committed" is sourced from "Commitment"
    And the key figure "Adjustment" is sourced from "Fee lines"
    And the key figure "Adjustment" is "verified"
    And the key point 4 is "supported"
    And the spoken text is kept
    And the checked verdict is "Matches — side letter rate"
    And the read for "c5" records the figure "3150000.0"

  # H317 — Happy path: a supported point is kept
  Scenario: Supported point kept
    When the answer checks run on the draft
    Then the key point 1 is "supported"
    And the key point 1 reads "Rate is 2.25%, not the fund's 2%: side letter"

  # E357 — Edge: a figure that is not in its lookup
  Scenario: Figure not found
    Given the draft has "₹31,50,000.00 [c5]" replaced by "₹31,75,000.00 [c5]"
    When the answer checks run on the draft
    Then the key figure "Charged" is "not_verified"

  # E358 — Edge: a call ref that was never made
  Scenario: Unknown source
    Given the draft has "₹56,00,00,000.00 [c1]" replaced by "₹56,00,00,000.00 [c42]"
    When the answer checks run on the draft
    Then the key figure "Committed" is "not_verified"

  # E359 — Edge: a lakh form matches the stored cents
  Scenario: Format variants match
    Given the draft has "₹31,50,000.00 [c5]" replaced by "₹31.50 lakh [c5]"
    When the answer checks run on the draft
    Then the key figure "Charged" is "verified"

  # E360 — Edge: a percent matches its fraction
  Scenario: Percent forms
    Given lookup "c7" returns "{\"rate\": 0.0225}"
    When the answer checks run on the draft
    Then the key figure "Rate" is "verified"

  # E361 — Edge: the rounding boundary of ₹31.50 lakh is ±₹500
  Scenario Outline: Rounding boundary
    Given the draft has "₹31,50,000.00 [c5]" replaced by "₹31.50 lakh [c5]"
    And lookup "c5" returns "{\"amount\": <stored>}"
    When the answer checks run on the draft
    Then the key figure "Charged" is "<state>"

    Examples:
      | stored     | state        |
      | 3150049.99 | verified     |
      | 3150500.01 | not_verified |

  # E362 — Edge: a spoken figure that is not a key figure
  Scenario: Spoken figure not a key figure
    Given the draft's Spoken is "That comes to thirty-two lakh."
    When the answer checks run on the draft
    Then the spoken text is "Here's what I found."

  # E363 — Edge: a spoken figure that is only a not-verified key figure
  Scenario: Spoken figure unverified
    Given the draft has "₹31,50,000.00 [c5]" replaced by "₹31,75,000.00 [c5]"
    And the draft's Spoken is "That comes to ₹31,75,000.00."
    When the answer checks run on the draft
    Then the spoken text is "Here's what I found."

  # E364 — Edge: too long, or too many figures
  Scenario Outline: Summary too long
    Given the draft's Spoken is "<spoken>"
    When the answer checks run on the draft
    Then the spoken text is "Here's what I found."

    Examples:
      | spoken                                                              |
      | One. Two. Three. Four.                                              |
      | It is ₹31,50,000.00, ₹56,00,00,000.00 and ₹25,890.41 in all.        |

  # E365 — Edge: an unsupported point and one citing nothing go to "Could not check"
  Scenario: Unsupported point moved
    Given the evidence check marks point 3 unsupported
    And the draft has "- The commitment is the base [c6]" replaced by "- The commitment is the base"
    When the answer checks run on the draft
    Then the key point 1 is "supported"
    And the key point 3 is "could_not_check"
    And the key point 4 is "could_not_check"

  # E366 — Error: the evidence call fails, points are "not checked" and the Spoken text is replaced
  Scenario: Evidence check unavailable
    Given the evidence check times out
    When the answer checks run on the draft
    Then the key point 1 is "not_checked"
    And the spoken text is "Here's what I found."

  # X322 — Security: code in a key point is removed before parsing
  Scenario: Code removed before speaking
    Given the draft has "The charged amount matches the ledger [c5]" replaced by "Set in FeeCalculator#rate (app/models/fee.rb) [c5]"
    When the answer checks run on the draft
    Then the key point 2 does not mention "FeeCalculator"
    And the key point 2 does not mention "app/models"

  # X324 — Security: an access explanation replaces the whole answer on both brains
  Scenario: Access reply on both brains
    Given the draft has "side letter sets the rate" replaced by "side letter sets the rate. You don't have the Approver role"
    When the answer checks run on the draft
    Then the spoken text is "You don't have access to this, or it isn't available to you. Please contact support if you think you should."
    And there are no key figures and no key points
