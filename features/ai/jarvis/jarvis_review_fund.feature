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
    When Meera asks Jarvis to review the fund "Fund II"
    Then Jarvis is answered "Review started"
    And Jarvis is not told any figure
    And the review is a review run
    And the deep run is "done"
    And the review has a fact "Uncalled (committed less called)" with the value "40000000.0"
    And the review has a fact "Called but not yet collected" with the value "5000000.0"
    And the review has a fact "Share of commitments called" with the value "60.0"
    And the review has a "low" flag saying "Part of the capital called is not yet collected"
    And the review has the sections "Capital position, Performance, Calls and collections, Portfolio, Deadlines"
    And every finding of the review is verified

  # FUND-H2 — Which ratios moved since the previous date, and by how much?
  Scenario: Which ratios moved since last quarter?
    Given the fund "Fund II" has the ratio "TVPI" of "1.45" on "2026-09-30" and "1.60" on "2026-06-30"
    And the fund "Fund II" has the ratio "DPI" of "0.30" on "2026-09-30" and "0.10" on "2026-06-30"
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "TVPI moved down 0.15x since the previous date."
    And the review has a "low" flag saying "DPI moved up 0.20x since the previous date."
    And the review has a fact "TVPI (latest)" with the value "1.45x"
    And the review has a fact "TVPI (previous)" with the value "1.60x"
    And the review has a fact "TVPI change since the previous date" with the value "down 0.15x"
    And every finding of the review is verified

  # FUND-H3 — Which standard ratios are missing, and why?
  Scenario: Which ratios are missing?
    Given the fund "Fund II" has the ratio "TVPI" of "1.45" on "2026-12-01" and nothing earlier
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "medium" flag saying "DPI, RVPI, IRR, MOIC are not stored for this fund."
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
    Then the review has a "medium" flag saying "IRR is not defined on the fund's latest ratio date. It is not zero."
    And the review has a fact "IRR (latest)" with the value "Not defined"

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
    Then the review has a "high" flag saying "1 approved call past the due date still has money due. Named: Call 4."
    And the review has a fact "Still due on those calls" with the value "4500000.0"
    And the review has a fact "Days the oldest of them is past due" with the value "10"
    And the review has a fact "Call 4: still due" with the value "4500000.0"
    And every finding of the review is verified

  # FUND-H5 — Is any call past its due date without approval?
  Scenario: A call past due and not approved
    Given "Demo Capital" has the call "Call 4" of "Fund II" due 10 days ago and approved, with these remittances:
      | investor       | called  | collected | verified | notice sent |
      | Arora Holdings | 4500000 | 0         | no       | no          |
    And the call "Call 4" of "Fund II" is not approved
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "high" flag saying "1 call passed the due date without being approved. Named: Call 4."
    And the review has a fact "Call 4: days past the due date" with the value "10"
    And the review has no flag saying "approved call past the due date"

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
    And the review has a "medium" flag saying "The positions still held are valued below their cost."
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
    Given the fund "Fund II" has an open call "Call 6" due in 12 days
    When Meera asks Jarvis to review the fund "Fund II"
    Then the review has a "low" flag saying "1 deadline falls due in the next 30 days."
    And every finding of the review is verified

  # FUND-H8 — A feeder is not added to its master
  Scenario: A feeder fund
    Given "Demo Capital" has the fund "Fund II Feeder" with 20000000 committed, 10000000 called, 10000000 collected and 0 distributed
    And the fund "Fund II Feeder" is a feeder of the fund "Fund II"
    When Meera asks Jarvis to review the fund "Fund II Feeder"
    Then the review has a "low" flag saying "This fund is a feeder of Fund II."
    And the review has a fact "Master fund of this feeder" with the value "Fund II"

  Scenario: A master with a feeder
    Given "Demo Capital" has the fund "Fund II Feeder" with 20000000 committed, 10000000 called, 10000000 collected and 0 distributed
    And the fund "Fund II Feeder" is a feeder of the fund "Fund II"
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
