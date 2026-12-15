# add-support-assistant — allocation figures that look wrong: the lookups find the period a figure broke in, the
# figure it came from and the entry behind it (AllocationReview::MoveTrail, OddInputs, GapMatcher, LinkedFunds).
# The runs' entries are stored by the steps, as the engine leaves them; Meera asks in the real window.
@support_assistant @ai @allocation_answers
Feature: Support Assistant allocation answers

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And the fund has folios "GA-1,GA-2"
    And Golden Angels Fund I allocates with the formulas:
      | name               | rule_type                 | formula                                                              |
      | Capital Collected  | GenerateAccountEntry      | capital_commitment.capital_remittance_payments.sum(:amount_cents)    |
      | Operating Expenses | AllocateAccountEntry-Name | fund_account_entry.amount_cents * capital_commitment.percentage/100  |
      | Management Fees    | GenerateAccountEntry      | capital_commitment.committed_amount_cents * 0.02 / 4                 |
      | Total Expenses     | GenerateAccountEntry      | @management_fees + @operating_expenses                               |
      | NAV                | GenerateAccountEntry      | @capital_collected - @total_expenses                                 |

  # H42 — Happy path: the jump is followed from the figure Meera asked about to the uploaded entry it started at
  Scenario: A jump is followed to the uploaded entry
    Given Golden Angels Fund I was allocated for:
      | start_date | end_date   | Capital Collected | Operating Expenses | Management Fees | Total Expenses | NAV     |
      | 2026-01-01 | 2026-03-31 | 1000000           | 10000              | 5000            | 15000          | 985000  |
      | 2026-04-01 | 2026-06-30 | 1000000           | 110000             | 5000            | 115000         | 885000  |
    And the expense "Operating Expenses" of "110000" was uploaded for "2026-05-20"
    And the model will trace "Total Expenses" for the period ending "2026-06-30"
    And the model will answer "Total Expenses rose because of the Operating Expenses uploaded for 20 May."
    When Meera asks the Support Assistant "Why are total expenses so high in June?"
    Then the Support Assistant answers "because of the Operating Expenses uploaded for 20 May"
    And the traced figure went through "Total Expenses, Operating Expenses"
    And the trace ends at the uploaded entry of "110000"

  # H43 — Happy path: a large genuine call in the same quarter hides the mistake in the NAV; the expense is held against itself
  Scenario: An old mistake behind a genuine call
    Given Golden Angels Fund I was allocated for:
      | start_date | end_date   | Capital Collected | Operating Expenses | Management Fees | Total Expenses | NAV     |
      | 2026-01-01 | 2026-03-31 | 1000000           | 10000              | 5000            | 15000          | 985000  |
      | 2026-04-01 | 2026-06-30 | 3000000           | 310000             | 5000            | 315000         | 2685000 |
      | 2026-07-01 | 2026-09-30 | 3000000           | 11000              | 5000            | 16000          | 2984000 |
      | 2026-10-01 | 2026-12-31 | 3000000           | 12000              | 5000            | 17000          | 2983000 |
    And the model will trace "NAV" for the period ending "2026-12-31"
    And the model will answer "Operating Expenses were out of line in the June quarter."
    When Meera asks the Support Assistant "The NAV is lower than I estimated. Why?"
    Then the Support Assistant answers "out of line in the June quarter"
    And the trace names "Operating Expenses" out of line in the period ending "2026-06-30"

  # E59 — Edge case: a run to 8 June inside the quarter leaves its own balances there: the quarter is not the two added up
  Scenario: A shorter run inside the period is not counted twice
    Given Golden Angels Fund I was allocated for:
      | start_date | end_date   | Capital Collected | Operating Expenses | Management Fees | Total Expenses | NAV    |
      | 2026-01-01 | 2026-03-31 | 1000000           | 10000              | 5000            | 15000          | 985000 |
      | 2026-04-01 | 2026-06-08 | 1000000           | 10000              | 5000            | 15000          | 985000 |
      | 2026-04-01 | 2026-06-30 | 1000000           | 10000              | 5000            | 15000          | 985000 |
      | 2026-07-01 | 2026-09-30 | 1000000           | 10000              | 5000            | 15000          | 985000 |
    And the model will trace "Capital Collected" for the period ending "2026-09-30"
    And the model will answer "Capital collected has not changed."
    When Meera asks the Support Assistant "Did capital collected change since June?"
    Then the Support Assistant answers "has not changed"
    And the trace shows "Capital Collected" at "1000000" in every period

  # H44 — Happy path: Meera's sheet holds the whole year, the run one quarter: the lookup says so, and takes no side
  Scenario: A yearly figure against a quarter
    Given Golden Angels Fund I was allocated for:
      | start_date | end_date   | Capital Collected | Operating Expenses | Management Fees | Total Expenses | NAV    |
      | 2026-01-01 | 2026-03-31 | 1000000           | 10000              | 5000            | 15000          | 985000 |
    And the model will look up "trace_allocation_figure" for the period ending "2026-03-31" with:
      """
      {"name": "Management Fees", "user_figure": "20,000"}
      """
    And the model will answer "Your figure covers a whole year; the run covers one quarter."
    When Meera asks the Support Assistant "My sheet has a management fee of 20,000. Which is right?"
    Then the Support Assistant answers "the run covers one quarter"
    And the lookup "trace_allocation_figure" returned "a whole year, where the run has one quarter"
    And the lookup "trace_allocation_figure" returned "basis_differs"

  # H46 — Happy path: the difference is one entry uploaded twice, which comes before "your figure is half the run's".
  # The second copy is dated 5 days later: the app refuses the same entry twice on one date, so a real double upload
  # always differs in its date, and the lookup counts two within 31 days as one entered twice.
  Scenario: The difference is an entry uploaded twice
    Given the expense "Operating Expenses" of "10000" was uploaded for "2026-02-20"
    And the expense "Operating Expenses" of "10000" was uploaded for "2026-02-25"
    And Golden Angels Fund I was allocated for:
      | start_date | end_date   | Capital Collected | Operating Expenses | Management Fees | Total Expenses | NAV    |
      | 2026-01-01 | 2026-03-31 | 1000000           | 20000              | 5000            | 25000          | 975000 |
    And the model will look up "trace_allocation_figure" for the period ending "2026-03-31" with:
      """
      {"name": "Operating Expenses", "user_figure": "10,000"}
      """
    And the model will answer "An entry of 10,000 may have been uploaded twice."
    When Meera asks the Support Assistant "My sheet has operating expenses of 10,000. Why is yours double?"
    Then the Support Assistant answers "may have been uploaded twice"
    And the lookup "trace_allocation_figure" returned "one may have been entered twice"
    And the lookup "trace_allocation_figure" returned "check_record"

  # H45 — Happy path: the feeder's total is held against its own folios in the master fund
  Scenario: A feeder fund against its folio in the master fund
    Given Golden Angels Fund I was allocated for:
      | start_date | end_date   | Capital Collected | Operating Expenses | Management Fees | Total Expenses | NAV    |
      | 2026-01-01 | 2026-03-31 | 1000000           | 10000              | 5000            | 15000          | 985000 |
    And the feeder fund "Golden Angels Feeder" holds folio "GA-1" and was allocated for:
      | start_date | end_date   | Capital Collected | Operating Expenses | Management Fees | Total Expenses | NAV    |
      | 2026-01-01 | 2026-03-31 | 500000            | 25000              | 2500            | 27500          | 472500 |
    And the model will compare the feeder fund with the master fund for "Total Expenses"
    And the model will answer "The feeder fund's own operating expenses are higher."
    When Meera asks the Support Assistant "Why are the feeder fund's expenses higher than our folio in the master fund?"
    Then the Support Assistant answers "own operating expenses are higher"
    And the comparison says the feeder fund is "higher" because of "Operating Expenses"
