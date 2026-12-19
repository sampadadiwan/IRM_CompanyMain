# Jarvis reviews, phase 1 — the capital call review (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.4, §5, §6; business rules in the same
# file, "Phase 1 business rules"). "Review Call 4" starts a review run: the server builds the facts and flags in Ruby, as the user and by id, one
# Gemini 3.8 Flash call with no tools writes the review, and every figure is checked against the facts it cites before anything is shown or spoken.
# Gemini is never called: the writer is a fake chat that records the model asked for and the data sent (steps/ai/jarvis_review_steps.rb).
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis capital call review

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Demo Capital" has the call "Call 4" of "Fund II" due 10 days ago and approved, with these remittances:
      | investor       | called  | collected | verified | notice sent |
      | Arora Holdings | 4500000 | 0         | no       | yes         |
      | Bhatt Family   | 3000000 | 3000000   | no       | yes         |
      | Chopra Trust   | 2000000 | 2000000   | yes      | no          |
      | Desai Partners | 1500000 | 500000    | yes      | yes         |

  # H1 — Happy path, through the real tool-call endpoint: overdue, paid-but-unverified, short-paid and notice-not-sent investors each get their own flag
  Scenario: A call with late, unverified and unnotified investors
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a "high" flag saying "1 of 4 investors have paid nothing"
    And the review has a "high" flag saying "The call notice has not been sent to 1 of 4 investors. Named: Chopra Trust."
    And the review has a "medium" flag saying "Payments are recorded but not verified for 1 investor"
    And the review has a "medium" flag saying "1 investor has paid something but less than called"
    And the review has the sections "Where the call stands, Payments, Notices, Amounts and fees"
    And every finding of the review is verified
    And the review has 1 questions and 1 next steps
    And the review has no info flags

  # H2 — Happy path: the facts carry raw numbers worked out in Ruby; paid-but-unverified is not counted as not paid
  Scenario: Facts are Ruby arithmetic and unverified is not unpaid
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review has a fact "Investors who have paid nothing" with the value "1"
    And the review has a fact "Investors with payments recorded but not verified" with the value "1"
    And the review has a fact "Remittances in this call" with the value "4"
    And the review has a fact "Days past the due date" with the value "10"
    And the review has a fact "Still due from those who have paid nothing" with the value "4500000.0"
    And the review has a fact "Recorded but not verified" with the value "3000000.0"

  # H3 — Happy path: the spoken line is the verified one, and it is what the voice is given
  Scenario: Spoken line holds verified figures only
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review's spoken line contains "1 of 4 investors have paid nothing"

  # H4 — Happy path: the review's own page in the layout chosen from the mocks (Dec 19, 2026): verdict, key numbers, Needs you with each
  # flag's severity, Questions to ask, and the written review (folded) with each finding and the facts it cites
  Scenario: The review page
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    And Meera opens the page of the review
    Then the review page shows "Needs you"
    And the review page shows "Questions to ask"
    And the review page has an issue chip for "1 of 4 investors have paid nothing"
    And the review page has a "Download PDF" link
    And the review page shows "Where the call stands"
    And the page lists the fact "Investors who have paid nothing" under the finding

  # H5 — Happy path: a call with nothing wrong says "Nothing flagged" in a clean section
  Scenario: A clean call
    Given "Demo Capital" has the call "Call 9" of "Fund III" due 10 days ago and approved, with these remittances:
      | investor   | called  | collected | verified | notice sent |
      | Eapen Ltd  | 1000000 | 1000000   | yes      | yes         |
      | Fatima LLP | 2000000 | 2000000   | yes      | yes         |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 9"
    Then the "Notices" section of the review says "Nothing flagged."
    And the "Payments" section of the review says "Nothing flagged."
    And every finding of the review is verified

  # E1 — Edge case: a finding with a figure that is not the cited fact's is shown "not checked" and the spoken line falls back
  Scenario: A wrong number
    Given Gemini Flash changes "1 of 4 investors have paid nothing" to "2 of 4 investors have paid nothing" in every finding
    And Gemini Flash says "2 of 4 investors have paid nothing." in its spoken line
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the deep run is "done"
    And the review finding "2 of 4 investors have paid nothing" is "not_checked" because "number_mismatch"
    And the review finding "not verified" is "verified"
    And the review's spoken line is the safe line
    And the review's spoken line does not contain "2 of 4"

  # E2 — Edge case: a finding that cites a fact id the pack does not have
  Scenario: An unknown fact id
    Given Gemini Flash cites the fact "f999" in the finding containing "investors have paid nothing"
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the deep run is "done"
    And the review finding "investors have paid nothing" is "not_checked" because "unknown_fact"
    And the review finding "not verified" is "verified"

  # E3 — Edge case: a finding that cites nothing is not checked (only "Nothing flagged." needs no fact)
  Scenario: A finding with no citation
    Given Gemini Flash cites no fact in the finding containing "investors have paid nothing"
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review finding "investors have paid nothing" is "not_checked" because "no_citation"

  # E4 — Edge case: a figure that is another fact's, not one the finding cites, is not accepted (the deep answers' check would have let it through)
  Scenario: A figure from a fact the finding does not cite
    Given Gemini Flash rewrites the finding containing "investors have paid nothing" as "7 investors have paid nothing."
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review finding "7 investors have paid nothing." is "not_checked" because "number_mismatch"

  # E5 — Edge case: Indian grouping and "lakh" wording are the same figure as the raw number
  Scenario: Indian wording of an amount
    Given Gemini Flash rewrites the finding containing "investors have paid nothing" as "1 of 4 investors paid nothing: 45,00,000 or 45 lakh is still due."
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review finding "45 lakh" is "verified"

  # E6 — Edge case: a recommendation is not a finding
  Scenario: A recommendation
    Given Gemini Flash rewrites the finding containing "investors have paid nothing" as "We recommend the fund sell its position."
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review finding "We recommend" is "not_checked" because "recommendation"

  # E7 — Edge case: markup in what the model writes is shown as text
  Scenario: HTML in the review
    Given Gemini Flash rewrites the finding containing "investors have paid nothing" as "<img src=x onerror=alert(1)> Nothing flagged."
    When Meera asks Jarvis to review the capital call "Call 4"
    And Meera opens the page of the review
    Then the review page shows "<img src=x onerror=alert(1)>"
    And the page shows the text "<img src=x onerror=alert(1)>" and no markup of it

  # E8 — Edge case: the model's reply is not JSON; the run fails with a fixed key and nothing is shown as a review
  Scenario: A reply that is not JSON
    Given Gemini Flash replies with text that is not JSON
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review run failed with "model_error"

  # E9 — Edge case: more remittances than the review reads: it says "N of M" and totals nothing beyond what it read
  Scenario: A capped list
    Given the review reads at most 2 remittances
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review has a "low" flag saying "Only 2 of 4 remittances were read"
    And the review has a fact "Remittances in this call" with the value "4"
    And the review has a fact "Remittances read for this review" with the value "2"
    And every finding of the review is verified

  # E11 — Edge case (owner review, Dec 19, 2026): a check's rule key never reaches the reader, and when no notice can go out (the call
  # is not approved) the notice flag names nobody, since the list would only repeat the "paid nothing" names
  Scenario: Plain wording on an unapproved call
    Given the capital call "Call 4" is not approved and no notice has been sent
    And the call's check reports "Approval rule: capital_call_notices_not_generated" saying "Call notices have not been generated"
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review has a "medium" flag saying "Approval rule: Call notices have not been generated"
    And the review has no flag saying "capital_call_notices_not_generated"
    And the review has a "low" flag saying "The call notice has not been sent to 4 of 4 investors, and the call is not approved, so no notice can go out yet."
    And the review's notice flag names no investor

  # E12 — Edge case (owner review, Dec 19, 2026, after the first real Flash review): the writer is handed each figure as a reader sees it
  # (grouped money, a written-out date) so the review never shows "USD 5585744.78" or "2025-03-30"; a tool's internal mode key
  # ("stored_only") becomes words; a long check message is cut at a sentence, never mid-word
  Scenario: The writer gets readable figures and plain words
    Given "Demo Capital" has the call "Call 9" of "Fund II" due 10 days ago and approved, with these remittances:
      | investor       | called  | collected | verified | notice sent | percentage |
      | Eswar Capital  | 4500000 | 0         | no       | yes         | 10         |
      | Fernandes LLP  | 3000000 | 3000000   | yes      | yes         | 10         |
      | Gill Family    | 2000000 | 2000000   | yes      | yes         | 10         |
      | Hegde Partners | 1500000 | 1500000   | yes      | yes         | 20         |
    And the call's check reports "Approval rule" saying a message of 60 sentences
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 9"
    Then the review writer's data shows the fact "Amount called" as "11,000,000.00"
    And the review writer's data shows the fact "Due date" written out
    And the review writer's data does not mention "stored_only"
    And the review's "Check: Approval rule" fact ends at a sentence

  # X1 — Error case: Flash only. A firm that pins Claude still gets gemini-3.8-flash, and the writer is asked once
  Scenario: A firm pinned to Claude still gets Flash
    Given Demo Capital also has an Anthropic key
    And Demo Capital pins the deep model "claude-opus-5-5"
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the deep run is "done"
    And the deep run used the model "gemini-3.8-flash"
    And the review writer was asked once for the model "gemini-3.8-flash"
    And the review writer was given no tools

  # X2 — Error case: no Gemini key means no review, whatever other keys the firm has
  Scenario: No Gemini key
    Given Demo Capital has no Gemini key but has an Anthropic key
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then Jarvis is answered "Reviews need the firm's Gemini key."
    And no deep run exists
    And the review writer was not asked

  # X3 — Error case: the model declines; the review fails and is not retried on another model, even with Claude and GPT keys
  Scenario: A refusal is not retried
    Given Demo Capital also has an Anthropic key
    And Demo Capital also has an OpenAI key
    And Gemini Flash declines to answer
    When Meera asks Jarvis to review the capital call "Call 4"
    Then the review run failed with "refused"
    And the review writer was asked once for the model "gemini-3.8-flash"

  # X4 — Error case: another firm's call reads as not found, nothing starts and the writer is not asked
  Scenario: Another firm's call
    Given "Rival Capital" has the call "Rival Call" of "Rival Fund" due 10 days ago and approved, with these remittances:
      | investor      | called | collected | verified | notice sent |
      | Zed Holdings  | 100000 | 0         | no       | no          |
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Rival Call" of another firm
    Then Jarvis is answered "I can't find that capital call in your account."
    And no deep run exists
    And the review writer was not asked

  # X5 — Error case: an id that does not exist reads the same
  Scenario: An unknown id
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call with the id 99999999
    Then Jarvis is answered "I can't find that capital call in your account."
    And no deep run exists

  # X6 — Error case: a distribution that does not exist reads as missing (distributions are built: features/ai/jarvis/jarvis_review_distribution.feature)
  Scenario: A distribution that is not there
    When Meera asks Jarvis to review the capital distribution with the id 999999
    Then Jarvis is answered "I can't find that capital distribution in your account."
    And no deep run exists

  # X7 — Error case: a review counts against the day's deep answer limit and the one-at-a-time rule like any deep run
  Scenario: The daily limit
    Given Meera has 20 deep runs today
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the capital call "Call 4"
    Then Jarvis is answered "You've reached today's limit of 20 deep answers."
    And the review writer was not asked
