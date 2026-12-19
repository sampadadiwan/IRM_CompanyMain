# Jarvis reviews, the distribution review (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.4, business rules DIST-* at the end of that file).
# "Review Distribution 3": the pack reads the distribution and its payments as the user, works out every figure in Ruby, one Gemini 3.8 Flash call
# with no tools writes the review, and every figure is checked against the facts it cites. Gemini is never called (the fake writer of
# steps/ai/jarvis_review_steps.rb).
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis capital distribution review

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Demo Capital" has the distribution "Distribution 3" of "Fund II" dated 10 days ago, approved, with these payments:
      | investor       | gross   | net     | percentage | completed | notice sent |
      | Arora Holdings | 1000000 | 900000  | 10         | no        | no          |
      | Bhatt Family   | 2000000 | 1800000 | 20         | yes       | yes         |
      | Chopra Trust   | 3000000 | 2700000 | 30         | yes       | yes         |
      | Desai Partners | 4000000 | 3600000 | 40         | no        | yes         |

  # DIST-H1 — Which payments are not marked completed, and how much is still to be paid?
  Scenario: Which payments are not marked completed and how much is still to be paid?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the deep run is "done"
    And the review has a "high" flag saying "2 of 4 payments are not marked completed. The distribution date passed 10 days ago."
    And the review has a fact "Payments not marked completed" with the value "2"
    And the review has a fact "Net not yet marked paid" with the value "4500000.0"
    And the review has a fact "Days past the distribution date" with the value "10"
    And the review has the sections "Where the distribution stands, Amounts and totals, Payments, Notices and units"
    And every finding of the review is verified

  # DIST-H2 — Have the notices gone to every investor?
  Scenario: Have the distribution notices gone to every investor?
    Given the notice of the payment of "Bhatt Family" in "Distribution 3" has not been sent
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has a "high" flag saying "The distribution notice has not been sent to 1 of 2 completed payments. Named: Bhatt Family."
    And the review has a fact "Completed payments whose notice has not been sent" with the value "1"

  # DIST-H3 — Do gross, net, carry and fee reconcile? Gross and net are never added; the gap and the carry and fee stand beside it.
  Scenario: Do gross, net, carry and fee reconcile?
    Given the distribution "Distribution 3" carries 200000 of carry and 50000 of fee
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has a fact "Gross amount of the distribution (before tax and deductions)" with the value "10000000.0"
    And the review has a fact "Net amount of the distribution (what investors receive)" with the value "9000000.0"
    And the review has a fact "Taken off between gross and net (tax, expenses, reinvestment)" with the value "1000000.0"
    And the review has a fact "Fee of the distribution" with the value "50000.0"
    And the review has a "low" flag saying "Gross is higher than net by the amount taken off"
    And the review has no flag saying "differs from the"

  # DIST-H4 — Does the distribution's gross equal what its payments add up to?
  Scenario: Does the distribution's gross equal what its payments add up to?
    Given the distribution "Distribution 3" states a gross of 11000000
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has a "low" flag saying "App totals out of sync: the gross stored on the distribution differs from its payments added up"
    And the review has a fact "Gross: difference" with the value "1000000.0"
    And the review has a fact "Gross of the payments added up" with the value "10000000.0"
    And every finding of the review is verified

  # DIST-H5 — Which LPs have no payment row, and why?
  Scenario: Which LPs have no payment in the distribution?
    Given the fund "Fund II" has a commitment of "Eapen Ltd" that has no payment in "Distribution 3"
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has a "high" flag saying "1 of 5 commitments have no payment in this distribution. Named: Eapen Ltd (F-eapen-ltd)."
    And the review has a fact "Commitments with no payment in this distribution" with the value "1"

  # DIST-H6 — Which payments differ from the investor's pro-rata share?
  Scenario: Which payments differ from their pro-rata share?
    Given "Demo Capital" has the distribution "Distribution 4" of "Fund III" dated 10 days ago, approved, with these payments:
      | investor    | gross  | net    | percentage | completed | notice sent |
      | Fatima LLP  | 100000 | 90000  | 10         | yes       | yes         |
      | Gupta Trust | 200000 | 180000 | 20         | yes       | yes         |
      | Hegde Sons  | 300000 | 270000 | 30         | yes       | yes         |
      | Iyer Family | 500000 | 450000 | 40         | yes       | yes         |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 4"
    Then the review has a "medium" flag saying "1 of 4 payments differ from the investor's percentage share of the distribution's income or face value for redemption. Named: Iyer Family."
    And the review has a fact "Iyer Family: income paid" with the value "500000.0"
    And the review has a fact "Iyer Family: income by percentage share" with the value "400000.0"

  # DIST-H7 — A distribution with nothing wrong says "Nothing flagged"
  Scenario: A clean distribution
    Given "Demo Capital" has the distribution "Distribution 5" of "Fund IV" dated 10 days ago, approved, with these payments:
      | investor   | gross  | net    | percentage | completed | notice sent |
      | Jain Ltd   | 100000 | 100000 | 50         | yes       | yes         |
      | Kapoor LLP | 100000 | 100000 | 50         | yes       | yes         |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 5"
    Then the "Payments" section of the review says "Nothing flagged."
    And the "Notices and units" section of the review says "Nothing flagged."
    And every finding of the review is verified

  # DIST-E1 — Is it approved? A past distribution that is not approved is the sharpest finding, and no notice can go out
  Scenario: Is the distribution approved?
    Given "Demo Capital" has the distribution "Distribution 6" of "Fund V" dated 10 days ago, unapproved, with these payments:
      | investor  | gross  | net    | percentage | completed | notice sent |
      | Lal Ltd   | 100000 | 100000 | 50         | no        | no          |
      | Mehta LLP | 100000 | 100000 | 50         | no        | no          |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 6"
    Then the review has a "high" flag saying "The distribution date has passed (10 days ago) and the distribution is not approved."
    And the review has no flag saying "distribution notice has not been sent"
    And the review has a "low" flag saying "2 of 2 payments are not marked completed."

  # DIST-E7 — An imported distribution is exempt from approval and notice flags
  Scenario: An imported distribution is not flagged for approval or notices
    Given "Demo Capital" has the distribution "Distribution 8" of "Fund VII" dated 10 days ago, unapproved, with these payments:
      | investor | gross  | net    | percentage | completed | notice sent |
      | Nair Ltd | 100000 | 100000 | 100        | yes       | no          |
    And the distribution "Distribution 8" is an imported record
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 8"
    Then the review has no flag saying "is not approved"
    And the review has no flag saying "notice has not been sent"

  # DIST-E8 — A fund that does not send notices on completion says so, instead of a permanent high flag
  Scenario: Notices switched off on completion
    Given the distribution "Distribution 3" does not send notices on completion
    And the notice of the payment of "Bhatt Family" in "Distribution 3" has not been sent
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has a "low" flag saying "Sending the notice when a payment is completed is switched off"
    And the review has no flag saying "notice has not been sent to"

  # DIST-E9 — An upload paying only some investors does not show the others as missing
  Scenario: An upload distribution paying a subset of investors
    Given the fund "Fund II" has a commitment of "Eapen Ltd" that has no payment in "Distribution 3"
    And the distribution "Distribution 3" is an upload that pays only some investors
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has no flag saying "have no payment in this distribution"

  # DIST-E10 — A distribution edited after its payments were made
  Scenario: A distribution edited after its payments were made
    Given the distribution "Distribution 3" has an Income of 12000000 edited after its payments were made
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has a "medium" flag saying "Totals:"

  # DIST-E2 — A capped list says "N of M" and nothing is reconciled over it
  Scenario: A capped list
    Given the distribution review reads at most 2 payments
    And the distribution "Distribution 3" states a gross of 11000000
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review has a "low" flag saying "Only 2 of 4 payments were read"
    And the review has no flag saying "differs from the"

  # DIST-E3 — A distribution with no payments at all
  Scenario: A distribution with no payments
    Given "Demo Capital" has the distribution "Distribution 7" of "Fund VI" dated 10 days ago, approved, with these payments:
      | investor | gross | net | percentage | completed | notice sent |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Distribution 7"
    Then the review has a "high" flag saying "No payments exist for this distribution"

  # DIST-E4 — A wrong number in a finding is shown "not checked"
  Scenario: A wrong number in a distribution finding
    Given Gemini Flash changes "2 of 4 payments are not marked completed" to "7 of 4 payments are not marked completed" in every finding
    And Gemini Flash says "7 of 4 payments are not marked completed." in its spoken line
    When Meera asks Jarvis to review the capital distribution "Distribution 3"
    Then the review finding "7 of 4 payments are not marked completed" is "not_checked" because "number_mismatch"

  # DIST-X1 — Another firm's distribution reads as not found
  Scenario: Another firm's distribution
    Given "Rival Capital" has the distribution "Rival Dist" of "Rival Fund" dated 10 days ago, approved, with these payments:
      | investor     | gross  | net    | percentage | completed | notice sent |
      | Zed Holdings | 100000 | 100000 | 100        | no        | no          |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital distribution "Rival Dist" of another firm
    Then Jarvis is answered "I can't find that capital distribution in your account."
    And no deep run exists
    And the review writer was not asked
