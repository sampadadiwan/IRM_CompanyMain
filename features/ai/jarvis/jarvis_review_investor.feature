# Jarvis reviews, the LP review (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.8; business rules LP-* at the end of that file).
# "I'm meeting Arora Holdings — prepare me." One investor across every fund the user can see: late payments with days late, repeated lateness,
# notices not sent, distributions paid and pending, KYC expiry, onboarding, folio currency. The pack is worked out in Ruby, as the user, by the
# investor's id; Gemini is never called (the review steps' fake writer), and every figure is checked against the facts it cites.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis LP review

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Demo Capital" has the investor "Arora Holdings" with folios in "Fund II" and "Fund III" and these gaps:
      | gap |
      | late on calls, KYC expired, USD fund with an INR folio |

  # LP-H1 — Which calls is this LP late on, by how many days, and for how much?
  Scenario: Late payments with days late and what is owed
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a "high" flag saying "2 of 6 remittances are past their due date with a balance owed; the longest is 40 days late"
    And the review has a fact "Longest wait past a due date" with the value "40"
    And the investor review has a fact "Owed past the due date (INR)" of 7500000.0 "INR"
    And the review has a fact "Call 4 of Fund II: days late" with the value "40"
    And the review has a fact "Call 5 of Fund II: days late" with the value "10"
    And every finding of the review is verified

  # LP-H2 — Which LPs are late on more than one call? (one investor's repeated lateness: still owed plus paid after the due date)
  Scenario: Repeated lateness across calls
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "high" flag saying "This investor is late on 3 calls: 2 still owed past the due date and 1 paid after the due date"
    And the review has a fact "Calls paid after the due date" with the value "1"

  # LP-H3 — Is every figure per currency, never added across currencies?
  Scenario: Position per currency
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the investor review has a fact "Committed (INR)" of 10000000.0 "INR"
    And the investor review has a fact "Committed (USD)" of 2000000.0 "USD"
    And the investor review has a fact "Called, approved calls only, excluding fees (INR)" of 8600000.0 "INR"
    And the investor review has a fact "Uncalled, from approved calls (INR)" of 1400000.0 "INR"
    And the investor review has a fact "Uncalled, from approved calls (USD)" of 1500000.0 "USD"
    And the investor review has a fact "Collected, verified payments only, including fee payments (INR)" of 1000000.0 "INR"
    And the investor review has no fact "Committed"
    And the review has a "low" flag saying "never added across currencies"

  # LP-H4 — Which call notices has this LP not been sent?
  Scenario: Notices not sent
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "high" flag saying "The call notice has not been sent on 2 of 6 remittances although the call is approved"
    And the review has a fact "Of those, past the due date with a balance owed" with the value "1"

  # LP-H5 — What has this LP been paid, and what is pending?
  Scenario: Distributions paid and pending
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "high" flag saying "1 of 3 distribution payments are pending (not completed); 1 is already past the payment date"
    And the investor review has a fact "Distributions paid, net (INR)" of 800000.0 "INR"
    And the investor review has a fact "Distributions pending, net (INR)" of 250000.0 "INR"
    And the investor review has a fact "Distributed, net of completed payments (INR)" of 800000.0 "INR"
    And the review has a "low" flag saying "1 payment to this investor sits under a distribution that is not approved yet"

  # LP-H6 — Whose KYC has expired or is about to, and which folios have no KYC?
  Scenario: KYC and onboarding
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "high" flag saying "1 of 2 linked KYC has expired; the oldest expired 20 days ago"
    And the review has a "medium" flag saying "1 of 2 linked KYC expires within 60 days; the next in 30 days"
    And the review has a "medium" flag saying "1 of 2 linked KYC not verified yet"
    And the review has a "medium" flag saying "1 of 3 folios has no KYC linked"
    And the review has a "medium" flag saying "Onboarding is not complete for 1 of 3 folios"
    And the review has no secret KYC detail

  # LP-H7 — Is the page readable, with sections, severity and the facts under each finding?
  Scenario: The review page
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    And Meera opens the page of the review
    Then the review page shows "Late payments"
    And the review page shows "KYC and onboarding"
    And the review page has an issue chip for "2 of 6 remittances are past their due date"
    And the page lists the fact "Longest wait past a due date" under the finding

  # LP-H8 — A tidy LP says so
  Scenario: A clean investor
    Given "Demo Capital" has the investor "Bhatt Family Office" with one paid-up folio in "Fund IV"
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Bhatt Family Office"
    Then the "Late payments" section of the review says "Nothing flagged."
    And the "Notices" section of the review says "Nothing flagged."
    And the "KYC and onboarding" section of the review says "Nothing flagged."
    And the review has no flag saying "past their due date"
    And every finding of the review is verified

  # LP-E1 — A folio held in another currency than its fund: both figures, each in its own currency, nothing added
  Scenario: Folio currency differs from the fund currency
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "low" flag saying "1 folio is held in a different currency from the fund"
    And the investor review has a fact "Fund III (folio B-1): committed in the folio currency" of 160000000.0 "INR"
    And the investor review has a fact "Fund III (folio B-1): committed in the fund currency" of 2000000.0 "USD"

  # LP-E2 — A wrong number is kept but not trusted
  Scenario: A wrong number
    Given Gemini Flash changes "2 of 6 remittances are past their due date" to "3 of 6 remittances are past their due date" in every finding
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review finding "3 of 6 remittances are past their due date" is "not_checked" because "number_mismatch"

  # LP-E3 — More remittances than the review reads: "N of M", no totals over unread rows
  Scenario: A long history is read in part
    Given the investor review reads at most 2 remittances
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "medium" flag saying "Only the newest 2 of 6 remittances were read"
    And the review has a fact "Remittances of this investor" with the value "6"

  # LP-E4 — An investor with no commitments
  Scenario: No commitments
    Given the investor "Chopra Trust" has no commitments
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Chopra Trust"
    Then the review has a "medium" flag saying "has no commitments in any fund you can see"
    And the deep run is "done"

  # LP-E5 — Spoken line holds verified figures only
  Scenario: Spoken line
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review's spoken line contains "2 of 6 remittances are past their due date"

  # LP-X1 — The remittances cannot be read: the review says so instead of calling the LP clean
  Scenario: Remittances cannot be read
    Given the investor review cannot read the remittances
    And Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "high" flag saying "could not be read, so nothing about late payments or notices was checked"

  # LP-X2 — Another firm's investor, or an id that does not exist
  Scenario: Another firm's investor
    Given the investor "Desai Partners" belongs to another firm "Other Capital"
    When Meera asks Jarvis to review the investor "Desai Partners" of another firm
    Then Jarvis is answered "I can't find that investor in your account."
    And the review writer was not asked

  Scenario: An investor id that does not exist
    When Meera asks Jarvis to review the investor with the id 9999999
    Then Jarvis is answered "I can't find that investor in your account."

  # LP-X3 — The writer is asked once, on Flash, with no tools
  Scenario: Flash only
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review writer was asked once for the model "gemini-3.8-flash"
    And the review writer was given no tools

  # CFO review LP-A2 — called and uncalled come from approved calls only; the draft call's remittance is left out
  Scenario: Called ignores a draft call
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the investor review has a fact "Called, approved calls only, excluding fees (INR)" of 8600000.0 "INR"

  # CFO review LP-A5 — a draft call and a call whose notice never went out are not "late"
  Scenario: A draft or un-noticed call is not the LP's lateness
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a fact "Remittances past their due date with a balance owed" with the value "2"
    And the review has a "high" flag saying "the investor cannot be called late on those"

  # CFO review LP-A6 — an expired KYC no folio is linked to is not flagged
  Scenario: A replaced KYC is not flagged
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a fact "KYCs linked to folios" with the value "2"
    And the review has a fact "KYCs of this investor in all" with the value "3"
    And the review has a fact "KYCs expired" with the value "1"

  # CFO review LP-B5 — a pending approved distribution next to a past-due balance is shown together
  Scenario: Pending distribution while the LP owes
    Given Gemini Flash writes a review that follows the flags
    When Meera asks Jarvis to review the investor "Arora Holdings"
    Then the review has a "medium" flag saying "approved distribution payment is pending while the investor still owes on 2 past-due remittances"
