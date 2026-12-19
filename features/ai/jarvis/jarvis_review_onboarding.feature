# Jarvis reviews — investor onboarding of a fund (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.7; business rules ONB-*, "Investor onboarding
# review" at the end of that file). "Who is blocking the close of Fund II?" starts a review run: the pack is worked out in Ruby from the fund's
# commitments, the KYCs and the e-signature state behind them; Gemini (mocked here) only words it. Example data: Fund II, six LPs.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis investor onboarding review

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Demo Capital" has the fund "Fund II" with these commitments:
      | investor       | committed | recorded days ago | onboarded | kyc             | aml             | expiry in days | esign    | reminded |
      | Arora Holdings | 5000000   | 45                | no        | none            |                 |                | required |          |
      | Bhatt Family   | 3000000   | 40                | no        | link_sent 20    |                 |                | signed   | yes      |
      | Chopra Trust   | 2000000   | 10                | no        | completed 5     | no_match        | 30             |          |          |
      | Desai Partners | 1500000   | 60                | yes       | verified 50     | no_match        | -5             | signed   |          |
      | Eapen Ltd      | 1000000   | 90                | yes       | verified 80     | potential_match | 200            | signed   |          |
      | Fatima LLP     | 1000000   | 100               | yes       | verified 90     | no_match        | 400            | signed   |          |
    And "Bhatt Family"'s commitment in "Fund II" has a document whose e-signature request "failed"

  # ONB-H1 — Which commitments are not onboarded, and for how long?
  Scenario: Which commitments are still not onboarded, and for how long?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a "high" flag saying "3 of 6 commitments have not completed onboarding; the longest has waited 45 days. Named: Arora Holdings, Bhatt Family, Chopra Trust."
    And the review has a fact "Commitments with onboarding not completed" with the value "3"
    And the review has a fact "Committed by investors not yet onboarded" with the value "10000000.0"
    And the review has a fact "Share of the committed capital not yet onboarded" with the value "74.1"
    And the review has a fact "Arora Holdings: days since the commitment was recorded" with the value "45"
    And the review has the sections "Where onboarding stands, KYC and AML, Documents and signatures, Who to chase"
    And every finding of the review is verified

  # ONB-H2 — Which LPs have a commitment but no KYC at all?
  Scenario: Which investors have a commitment but no KYC linked?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "high" flag saying "1 of 6 commitments has no KYC linked, so there is nothing to verify. Named: Arora Holdings."
    And the review has a fact "Committed with no KYC linked" with the value "5000000.0"

  # ONB-H3 — Whose move is it: the investor's or ours?
  Scenario: Which KYCs are waiting on the fund and which on the investor?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "low" flag saying "1 KYC is submitted by the investor and waiting for the fund to verify; the fund has to act. Named: Chopra Trust."
    And the review has a "medium" flag saying "1 KYC is not yet submitted by the investor; the investor has to act. Named: Bhatt Family."
    And the review has a fact "Chopra Trust: days waiting" with the value "5"
    And the review has a fact "Bhatt Family: days waiting" with the value "20"

  # ONB-H4 — Is AML cleared for everyone?
  Scenario: Is AML cleared for every investor?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "high" flag saying "1 KYC has an AML result that is not cleared (a possible match). Named: Eapen Ltd."
    And the review has a "low" flag saying "1 KYC has no AML result recorded yet."

  # ONB-H5 — Which documents are not signed?
  Scenario: Which commitment documents are not signed?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "high" flag saying "1 of 6 commitments needs e-signed documents that are not signed yet. Named: Arora Holdings."
    And the review has a "high" flag saying "1 commitment has a document whose e-signature request failed, expired or was cancelled, so it must be sent again. Named: Bhatt Family."
    And the review has a fact "Committed with documents unsigned" with the value "5000000.0"

  # ONB-H6 — Who is blocking the close, and what do we chase?
  Scenario: Who has more than one thing outstanding?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "medium" flag saying "3 investors have more than one thing outstanding before they are fully onboarded. Named: Arora Holdings, Bhatt Family, Chopra Trust."
    And the review has a fact "Committed by those investors" with the value "10000000.0"
    And the review has a fact "Arora Holdings: things outstanding" with the value "3"

  # ONB-E2 — Which KYCs have expired or are about to?
  Scenario: Which KYCs have expired or expire within 60 days?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "high" flag saying "1 KYC has expired. Named: Desai Partners."
    And the review has a "medium" flag saying "1 KYC expires within 60 days. Named: Chopra Trust."
    And the review has a fact "Desai Partners: days since the KYC expired" with the value "5"

  # ONB-E3 — Who has been stuck on the KYC form for weeks, and were they reminded?
  Scenario: Who has been stuck on the KYC form for more than 14 days?
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "high" flag saying "1 investor has not submitted their KYC more than 14 days after the link was sent; 1 of them has had a reminder. Named: Bhatt Family."

  # ONB-E1 — A fund with nothing outstanding says so
  Scenario: A fund where everyone is onboarded
    Given "Demo Capital" has the fund "Fund III" with these commitments:
      | investor   | committed | recorded days ago | onboarded | kyc         | aml      | expiry in days | esign  |
      | Gupta LLP  | 1000000   | 100               | yes       | verified 90 | no_match | 400            | signed |
      | Hegde Ltd  | 2000000   | 100               | yes       | verified 90 | no_match | 400            | signed |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund III"
    Then the "Where onboarding stands" section of the review says "Nothing flagged."
    And the "Who to chase" section of the review says "Nothing flagged."
    And every finding of the review is verified

  # ONB-E4 — More commitments than the review reads: "N of M"
  Scenario: A capped list of commitments
    Given the onboarding review reads at most 2 commitments
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review has a "low" flag saying "Only 2 of 6 commitments were read"
    And the review has a fact "Commitments in this fund" with the value "6"
    And the review has a fact "Commitments read for this review" with the value "2"

  # ONB-X2 — A wrong number in the writer's reply is not shown as checked
  Scenario: A wrong count of commitments
    Given Gemini Flash changes "3 of 6 commitments have not completed" to "5 of 6 commitments have not completed" in every finding
    When Meera asks Jarvis to review the onboarding of "Fund II"
    Then the review finding "5 of 6 commitments have not completed" is "not_checked" because "number_mismatch"
    And the review finding "has no KYC linked" is "verified"

  # ONB-X1 — Another firm's fund reads as not found
  Scenario: Another firm's fund
    Given "Rival Capital" has the fund "Rival Fund" with these commitments:
      | investor     | committed | recorded days ago | onboarded | kyc  | esign |
      | Zed Holdings | 100000    | 10                | no        | none |       |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the onboarding of "Rival Fund" of another firm
    Then Jarvis is answered "I can't find that fund onboarding in your account."
    And no deep run exists
    And the review writer was not asked
