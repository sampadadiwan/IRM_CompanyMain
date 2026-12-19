# Jarvis reviews, the fund review (docs/modules/ai/jarvis/jarvis_reviews_design.md §3.1 and §3.5; business rules FUND-* in the same file).
# "Review Fund II" starts a review run: the pack reads the fund's totals, ratios (and what moved them), past-due calls, holdings and deadlines as
# the user, works out every figure in Ruby, one Gemini 3.8 Flash call with no tools writes it, and each figure is checked against the facts it cites.
# Gemini is never called: the writer is the review feature's fake chat.
@jarvis @support_assistant @ai @rack_test
Feature: Jarvis fund review

  Background:
    Given "Meera Iyer" is a GP user at "Demo Capital" with Jarvis and deep answers on
    And Meera has started Jarvis
    And "Demo Capital" has the fund "Fund II" with 100000000 committed, 60000000 called, 55000000 collected and 10000000 distributed
    And Gemini Flash writes a review that follows the flags

  # FUND-H1 — How much is committed, called, collected, uncalled and distributed?
  Scenario: What is uncalled and what has been collected?
    Given the fund "Fund II" has an approved call "Call 1" of 60000000 not yet due
    And the fund "Fund II" has a draft call "Call 9" of 7000000 not yet due
    When Meera asks Jarvis to review the fund "Fund II"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a fact "Uncalled (committed less called)" with the value "40000000.0"
    And the review has a fact "Called (approved calls only)" with the value "60000000.0"
    And the review has a fact "Collected (verified payments only)" with the value "55000000.0"
    And the review has a fact "Share of commitments called" with the value "60.0"
    And the review has no flag saying "not yet collected"
    And the review has the sections "Capital position, Performance, Calls and collections, Portfolio, Deadlines"
    And every finding of the review is verified

  # FUND-H1 — Is the distributed figure gross or net, and is any of it unpaid?
  Scenario: How much was really paid out, and what is declared but not paid?
    Given the fund "Fund II" has an approved distribution "Dist 1" with a paid payment of 6000000 and an unpaid payment of 3000000 due 5 days ago
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a fact "Distributed, gross declared (includes payments not yet made)" with the value "9000000.0"
    And the review has a fact "Distributed, net paid (completed payments)" with the value "6000000.0"
    And the review has a fact "Declared and approved, not yet paid (net)" with the value "3000000.0"
    And the review has a "medium" flag saying "1 approved distribution payment is past the payment date and not completed."
    And every finding of the review is verified

  # FUND-H1 — Called above committed: high, with the recallable note
  Scenario: Called more than committed
    Given the fund "Fund II" has an approved call "Call 1" of 120000000 not yet due
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "high" flag saying "recallable or recycled distributions"

  # FUND-H2 — Which ratios moved since the previous date, and by how much?
  Scenario: Which ratios moved since last quarter?
    Given the fund "Fund II" has the ratio "TVPI" of "1.45" on "2026-09-30" and "1.60" on "2026-06-30"
    And the fund "Fund II" has the ratio "DPI" of "0.30" on "2026-09-30" and "0.10" on "2026-06-30"
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "TVPI moved down 0.15x since the previous quarter-end."
    And the review has a "low" flag saying "DPI moved up 0.20x since the previous quarter-end."
    And the review has a fact "TVPI (latest)" with the value "1.45x"
    And the review has a fact "TVPI (previous)" with the value "1.60x"
    And the review has a fact "TVPI change since the previous date" with the value "down 0.15x"
    And every finding of the review is verified

  # FUND-H2 — A change below the threshold is rounding, and a mid-quarter run is not the comparison date
  Scenario: A tiny change, and an ad-hoc earlier run, are not a quarter movement
    Given the fund "Fund II" has the ratio "TVPI" of "1.45" on "2026-09-30" and "1.44" on "2026-06-30"
    And the fund "Fund II" has the ratio "DPI" of "0.30" on "2026-09-30" and "0.10" on "2026-08-15"
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has no flag saying "TVPI moved"
    And the review has no flag saying "DPI moved"
    And the review has a "low" flag saying "DPI has no stored value at the previous quarter-end"

  # FUND-H3 — Which ratio is the fund's own: the exact name, with the variants apart and labelled
  Scenario: A tracking-currency TVPI is not the fund's TVPI
    Given the fund "Fund II" has the ratio "TVPI" of "1.45" on "2026-12-01" and nothing earlier
    And the fund "Fund II" has the ratio "TVPI (USD)" of "1.90" on "2026-12-01" and nothing earlier
    And the fund "Fund II" has the ratio "Net IRR" of "11.00" on "2026-12-01" and nothing earlier
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a fact "TVPI (latest)" with the value "1.45x"
    And the review has a fact "Variant ratio: TVPI (USD)" with the value "1.90x as of 2026-12-01, tracking currency USD"
    And the review has a "low" flag saying "2 other ratios"
    And the review has a "medium" flag saying "DPI, RVPI, MOIC are not stored for this fund."

  # FUND-H3 — Which standard ratios are missing, and why?
  Scenario: Which ratios are missing?
    Given the fund "Fund II" has the ratio "TVPI" of "1.45" on "2026-12-01" and nothing earlier
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "DPI, RVPI, XIRR, MOIC are not stored for this fund."
    And the review has a fact "Standard ratios with no stored value" with the value "4"
    And every finding of the review is verified

  # FUND-E1 — No ratios at all is a high flag
  Scenario: No ratios stored
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "high" flag saying "No ratios are stored for this fund."

  # FUND-E2 — An IRR with no defined rate is not zero
  Scenario: An IRR that is not defined
    Given the fund "Fund II" has the ratio "XIRR" with no defined value on "2026-12-01"
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "XIRR is not defined on the fund's latest ratio date. It is not zero."
    And the review has a fact "XIRR (latest)" with the value "Not defined"

  # FUND-E3 — Ratios not worked out for a long time
  Scenario: Ratios are stale
    Given the fund "Fund II" has the ratio "TVPI" of "1.45" on "2026-01-31" and nothing earlier
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "The latest ratios were worked out for a date"
    And the review has a fact "Ratios as of" with the value "2026-01-31"

  # FUND-H4 — Which calls are overdue and how much is still owed?
  Scenario: Which calls are overdue and how much is still owed?
    Given "Demo Capital" has the call "Call 4" of "Fund II" due 10 days ago and approved, with these remittances:
      | investor       | called  | collected | verified | notice sent |
      | Arora Holdings | 4500000 | 0         | no       | yes         |
      | Chopra Trust   | 2000000 | 2000000   | yes      | yes         |
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "high" flag saying "1 LP is past the due date on approved calls and still owes money. Named, largest first: Arora Holdings."
    And the review has a fact "Still due from those LPs (verified payments only)" with the value "4500000.0"
    And the review has a fact "Days the oldest is past due" with the value "10"
    And the review has a fact "Arora Holdings: still due" with the value "4500000.0"
    And every finding of the review is verified

  # FUND-H4 — An LP who has paid but is not yet verified is not a default, and another LP's overpayment hides nothing
  Scenario: Who is in default and who is just waiting to be verified?
    Given "Demo Capital" has the call "Call 4" of "Fund II" due 10 days ago and approved, with these remittances:
      | investor       | called  | collected | verified | notice sent |
      | Arora Holdings | 4500000 | 0         | no       | yes         |
      | Chopra Trust   | 2000000 | 2000000   | no       | yes         |
      | Desai Family   | 1000000 | 1500000   | yes      | yes         |
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "high" flag saying "1 LP is past the due date on approved calls and still owes money. Named, largest first: Arora Holdings."
    And the review has a "low" flag saying "1 LP past the due date has paid in full but the payment is not yet verified. This is not a default."
    And the review has a fact "Under verification" with the value "2000000.0"
    And every finding of the review is verified

  # FUND-H5 — Is any call past its due date without approval?
  Scenario: A call past due and not approved
    Given "Demo Capital" has the call "Call 4" of "Fund II" due 10 days ago and approved, with these remittances:
      | investor       | called  | collected | verified | notice sent |
      | Arora Holdings | 4500000 | 0         | no       | no          |
    And the call "Call 4" of "Fund II" is not approved
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "1 call passed the due date without being approved. Named, the longest first (1 of 1): Call 4."
    And the review has a fact "Call 4: days past the due date" with the value "10"
    And the fund review has no "high" flag in the section "Calls and collections"
    And the review has no flag saying "past the due date on approved calls"

  # FUND-H6 — Does the fund have anything written off, or held below cost?
  Scenario: What is written off and what is held below cost?
    Given the fund "Fund II" has the position "Acme Robotics" with "quantity=100; bought_quantity=100; bought=5000000; cost=5000000; fmv=4000000; unrealized=-1000000"
    And the fund "Fund II" has the position "Bolt Foods" with "quantity=0; bought_quantity=50; bought=2000000"
    And the fund "Fund II" has the position "Cobalt Labs" with "quantity=0; bought_quantity=10; bought=3000000; sold=6000000"
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a fact "Positions still held" with the value "1"
    And the review has a fact "Positions fully exited" with the value "1"
    And the review has a fact "Positions written off" with the value "1"
    And the review has a fact "Cost of the positions still held" with the value "5000000.0"
    And the review has a fact "Fair market value of the positions still held" with the value "4000000.0"
    And the review has a "medium" flag saying "1 position still held below cost. Named, the largest shortfall first: Acme Robotics."
    And the review has a fact "Acme Robotics: below cost by" with the value "1000000.0"
    And the review has a "medium" flag saying "1 position written off. Named: Bolt Foods."
    And every finding of the review is verified

  # FUND-E4 — A position held at zero value
  Scenario: A holding carried at zero
    Given the fund "Fund II" has the position "Dune Energy" with "quantity=10; bought_quantity=10; bought=1000000; cost=1000000; fmv=0; unrealized=-1000000"
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "1 position still held at zero fair market value. Named: Dune Energy."

  # FUND-E5 — More positions than the review reads: "N of M", and no holding total claims to cover the rest
  Scenario: More positions than are read
    Given the fund "Fund II" has the position "Acme Robotics" with "quantity=100; bought_quantity=100; bought=5000000; cost=5000000; fmv=4000000; unrealized=-1000000"
    And the fund "Fund II" has the position "Bolt Foods" with "quantity=10; bought_quantity=10; bought=2000000; cost=2000000; fmv=3000000; unrealized=1000000"
    And the fund "Fund II" has the position "Cobalt Labs" with "quantity=10; bought_quantity=10; bought=3000000; cost=3000000; fmv=3500000; unrealized=500000"
    And the fund review reads at most 2 positions
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "low" flag saying "Only 2 of 3 positions were read, so no holding totals are given."
    And the review has no fact labelled "Cost of the positions still held"

  # FUND-H7 — What falls due soon?
  Scenario: What deadlines are close?
    Given the fund "Fund II" has an upcoming distribution "Dist 6" in 12 days
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "low" flag saying "1 deadline falls due in the next 30 days."
    And every finding of the review is verified

  # FUND-H8 — A feeder is not added to its master
  Scenario: A feeder fund
    Given "Demo Capital" has the fund "Fund II Feeder" with 20000000 committed, 10000000 called, 10000000 collected and 0 distributed
    And the fund "Fund II Feeder" is a feeder of the master fund "Fund II"
    When Meera asks Jarvis to review the fund "Fund II Feeder"
    Then the review has a "low" flag saying "This fund is a feeder of Fund II."
    And the review has a fact "Master fund of this feeder" with the value "Fund II"

  Scenario: A feeder holds no companies of its own
    Given "Demo Capital" has the fund "Fund II Feeder" with 20000000 committed, 10000000 called, 10000000 collected and 0 distributed
    And the fund "Fund II Feeder" is a feeder of the master fund "Fund II"
    When Meera asks Jarvis to review the fund "Fund II Feeder"
    Then the review has a "low" flag saying "This feeder fund's exposure is through Fund II"
    And the review has no flag saying "holds no positions yet"

  # FUND-H7 — An old overdue duty is not lost
  Scenario: A compliance duty missed two months ago is still listed
    Given the fund "Fund II" has an overdue duty "Quarterly SEBI report" 60 days ago
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "high" flag saying "1 deadline is overdue and not done. Named (1 of 1): Quarterly SEBI report."
    And the deadlines were read from at least 300 days back and without capital calls

  Scenario: A master with a feeder
    Given "Demo Capital" has the fund "Fund II Feeder" with 20000000 committed, 10000000 called, 10000000 collected and 0 distributed
    And the fund "Fund II Feeder" is a feeder of the master fund "Fund II"
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "low" flag saying "1 feeder fund invest through this master (Fund II Feeder)."

  # FUND-X1 — A snapshot is a historical copy, not a fund to review
  Scenario: A snapshot fund
    Given the fund "Fund II" is a snapshot taken on "2026-06-30"
    When Meera asks Jarvis to review the fund "Fund II"
    Then Jarvis is answered "I can't find that fund in your account."
    And no deep run exists
    And the review writer was not asked

  # FUND-X2 — Another firm's fund reads as missing
  Scenario: Another firm's fund
    Given "Rival Capital" has the fund "Rival Fund" with 1000 committed, 500 called, 400 collected and 0 distributed
    When Meera asks Jarvis to review the fund "Rival Fund" of another firm
    Then Jarvis is answered "I can't find that fund in your account."
    And no deep run exists
    And the review writer was not asked

  # FUND-X3 — Flash only, one call, no tools
  Scenario: Flash is the only model
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review writer was asked once for the model "gemini-3.8-flash"
    And the review writer was given no tools
