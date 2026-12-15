@funds
Feature: LP fund page stats cards for calls and distributions
  On the LP fund page, the Calls section shows Called (before fees) / Fees / Collected / Under Verification / Due / Overdue
  cards (verified basis: a payment is collected once the fund verifies it) and the
  Distributions section shows Total / Received / Pending / Last distribution cards, over every row
  the LP can see in the fund (CapitalRemittance.lp_totals, CapitalDistributionPayment.lp_totals).
  Every card is the total of a grid column the LP sees below it - as displayed, to the paisa - so the
  cards and the grid can never disagree. The fund owner's lists show no such cards.
  Amounts in the tables below are in major units (rupees) of the fund currency.

  Background:
    Given there is a user "first_name=Gita" for an entity "entity_type=Investment Fund;enable_funds=true"
    And the user has role "company_admin"
    And there is a fund "name=Stats Fund;currency=INR" for the entity
    And there is an existing investor "" with "1" users
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor

  # S1 — Edge case: Collected is verified payments only - Call 3's 150,000 is recorded but unverified, so it shows under
  #      Under Verification and stays due (the LP grid's Collected Amount / Under Verification columns)
  # S2 — Edge case: Due is the grid's "Due Amount" total (call + fee - verified collected per row), so Call 4's verified 30,000
  #      overpayment offsets the others; it equals the commitment's Due Amount (counters are verified-only too)
  # S3 — Edge case: Overdue is the "Due Amount" total of the Overdue rows only (Call 2: 210,000 - 50,000; Call 5: 40,000), with their count
  @rack_test
  Scenario: Remittance totals - each card is the total of the grid column the LP sees
    Given the LP has these remittances in the fund:
      | call   | call_amount | other_fee | collected | verified | status  |
      | Call 1 | 100000      | 0         | 100000    | true     | Paid    |
      | Call 2 | 200000      | 10000     | 50000     | true     | Overdue |
      | Call 3 | 150000      | 0         | 150000    | false    | Pending |
      | Call 4 | 50000       | 0         | 80000     | true     | Paid    |
      | Call 5 | 40000       | 0         | 0         | false    | Overdue |
    Then the LP remittance totals should be:
      | called             | 540000 |
      | fees               | 10000  |
      | collected          | 230000 |
      | under_verification | 150000 |
      | due                | 320000 |
      | overdue            | 200000 |
      | overdue_count      | 2      |
    And the LP remittance totals should equal the totals of the LP grid columns
    And the commitment card's due amount should equal the LP remittance due
    # S16 — Edge case: the LP grid's Status flags a recorded-but-unverified payment so a paid call doesn't read as a plain default;
    #       a call with nothing recorded (Call 5) or a verified one (Call 2) keeps its plain status
    And the LP grid status of "Call 3" should be "Pending · Payment under verification"
    And the LP grid status of "Call 5" should be "Overdue"
    And the LP grid status of "Call 2" should be "Overdue"
    And the LP grid status badges of "Call 3" should be "Pending:bg-warning, Payment under verification:bg-info"
    And the LP grid status badges of "Call 2" should be "Overdue:bg-danger"

  # S4 — Edge case: Total is the grid's "Net Payable" total (= Received + Pending); Gross Payable is not a card, since the legacy
  #      March row stores gross 0 and a gross total would understate what was paid
  # S5 — Edge case: Received is "Net Payable" of completed payments only; Pending is "Net Payable" of not-completed ones
  # S6 — Edge case: Last distribution is the completed row with the latest "Payment Date" - the June payment is later but not
  #      completed, and the March one has no payment date (blank in the grid), so February's is the last
  @rack_test
  Scenario: Distribution totals - each card is the total of the grid column the LP sees
    Given the LP has these distribution payments in the fund:
      | title    | distribution_date | payment_date | gross  | net   | tax   | completed |
      | Dist Jan | 2026-01-15        | 2026-01-20   | 100000 | 90000 | 10000 | true      |
      | Dist Mar | 2026-03-10        |              | 0      | 50000 | 0     | true      |
      | Dist Feb | 2026-02-01        | 2026-02-05   | 60000  | 54000 | 6000  | true      |
      | Dist Jun | 2026-06-01        | 2026-06-01   | 40000  | 36000 | 4000  | false     |
    Then the LP distribution totals should be:
      | total       | 230000     |
      | received    | 194000     |
      | pending     | 36000      |
      | last_amount | 54000      |
      | last_date   | 2026-02-05 |
    And the LP distribution totals should equal the totals of the LP grid columns

  # S7 — Edge case: the LP holds two fund access rights (by investor and by category), so the investor scope repeats every row;
  #      the controller's where(id: ...select(:id)) dedup keeps each row counted once
  @rack_test
  Scenario: An LP granted fund access twice is not double counted
    Given the LP has these remittances in the fund:
      | call   | call_amount | other_fee | collected | verified | status  |
      | Call 1 | 100000      | 0         | 40000     | true     | Overdue |
    And the LP has these distribution payments in the fund:
      | title    | distribution_date | payment_date | gross  | net   | tax   | completed |
      | Dist Jan | 2026-01-15        | 2026-01-20   | 100000 | 90000 | 10000 | true      |
    And the LP is granted access to the fund a second time
    Then the LP's investor scope should repeat each remittance and distribution payment
    And the LP remittance totals should be:
      | called        | 100000 |
      | collected     | 40000  |
      | due           | 60000  |
      | overdue       | 60000  |
      | overdue_count | 1      |
    And the LP distribution totals should be:
      | total       | 90000      |
      | received    | 90000      |
      | pending     | 0          |
      | last_amount | 90000      |
      | last_date   | 2026-01-20 |

  # S15 — Edge case: amounts carry fractional paise and the grid shows each row cut to whole paise
  #       (14,158,099.4088 shows as .40). The cards add the rows as shown, so Total is .60, not the
  #       .61 that summing the stored values first would show
  @rack_test
  Scenario: Cards add the grid rows as displayed, to the paisa
    Given the LP has these remittances in the fund:
      | call   | call_amount     | other_fee | collected      | verified | status  |
      | Call 1 | 14158099.4088   | 0         | 1000.0049      | true     | Overdue |
      | Call 2 | 33012890.2035   | 0.0066    | 33012890.2035  | true     | Paid    |
    And the LP has these distribution payments in the fund:
      | title    | distribution_date | payment_date | gross | net           | tax | completed |
      | Dist Jan | 2026-01-15        | 2026-01-20   | 0     | 33012890.2035 | 0   | true      |
      | Dist Jun | 2026-06-01        | 2026-06-01   | 0     | 14158099.4088 | 0   | false     |
    Then the LP remittance totals should equal the totals of the LP grid columns
    And the LP distribution totals should equal the totals of the LP grid columns

  # S8 — Edge case: the LP sees the remittance cards above their list in the lazily loaded Calls section, including
  #      Under Verification for Call 3's recorded-but-unverified payment (which stays in Due)
  Scenario: LP sees the remittance stats cards in the Calls section
    Given the LP has these remittances in the fund:
      | call   | call_amount | other_fee | collected | verified | status  |
      | Call 1 | 100000      | 0         | 100000    | true     | Paid    |
      | Call 2 | 200000      | 10000     | 50000     | true     | Overdue |
      | Call 3 | 150000      | 0         | 150000    | false    | Pending |
    And I login as the investor user
    When I open the Calls section of the fund page as the investor
    Then the LP remittance stats cards should be:
      | subtitle          | amount |
      | Called             | 450000 |
      | Fees               | 10000  |
      | Collected          | 150000 |
      | Under Verification | 150000 |
      | Due                | 310000 |
      | Overdue (1 call)   | 160000 |

  # S17 — Edge case: the LP fund page explains itself - each section header carries a one-line subtitle, every stats card an
  #       info tooltip saying how it is worked out, and the LP grid's money/status columns a header tooltip.
  #       Ratios and Portfolio are off for a new fund (FundEnabled::NEW_FUND_DEFAULTS), so they are switched on to show every section
  Scenario: LP sees section subtitles, card tooltips and column help in the Calls section
    Given the LP has these remittances in the fund:
      | call   | call_amount | other_fee | collected | verified | status  |
      | Call 1 | 100000      | 0         | 0         | false    | Overdue |
    And the fund shows its ratios and portfolio to investors
    And I login as the investor user
    When I open the Calls section of the fund page as the investor
    Then the fund page sections should show their subtitles
    And every LP remittance stats card should have a help tooltip
    And the LP grid headers "Status, Due Amount, Collected Amount, Under Verification, Payment Date" should have help tooltips

  # S9 — Edge case: with a pending payout, all four distribution cards show, the last one dated
  Scenario: LP sees the distribution stats cards in the Distributions section
    Given the LP has these distribution payments in the fund:
      | title    | distribution_date | payment_date | gross  | net   | tax   | completed |
      | Dist Jan | 2026-01-15        | 2026-01-20   | 100000 | 90000 | 10000 | true      |
      | Dist Jun | 2026-06-01        | 2026-06-01   | 40000  | 36000 | 4000  | false     |
    And I login as the investor user
    When I open the Distributions section of the fund page as the investor
    Then the LP distribution stats cards should be:
      | subtitle          | amount | date       |
      | Total Distributions | 126000 |            |
      | Received            | 90000  |            |
      | Pending Payout      | 36000  |            |
      | Last Distribution   | 90000  | 2026-01-20 |

  # S10 — Edge case: nothing pending, so the Pending Payout card is left out (a zero card is noise)
  Scenario: LP distribution stats hide the Pending card when it is zero
    Given the LP has these distribution payments in the fund:
      | title    | distribution_date | payment_date | gross  | net    | tax | completed |
      | Dist Jan | 2026-01-15        | 2026-01-20   | 100000 | 100000 | 0   | true      |
    And I login as the investor user
    When I open the Distributions section of the fund page as the investor
    Then the LP distribution stats cards should be:
      | subtitle          | amount | date       |
      | Total Distributions | 100000 |            |
      | Received            | 100000 |            |
      | Last Distribution   | 100000 | 2026-01-20 |
    And the LP distribution stats should not show the cards "Pending Payout, Gross Distributed, Tax Withheld"

  # S11 — Edge case: the fund owner's remittance list for the fund (fund_id of their own fund) gets no LP stats cards
  Scenario: Fund owner's remittance list shows no LP stats cards
    Given the LP has these remittances in the fund:
      | call   | call_amount | other_fee | collected | verified | status |
      | Call 1 | 100000      | 0         | 100000    | true     | Paid   |
    And I am signed in as the current user
    When I visit the fund's capital remittances list
    Then I should not see the LP remittance stats
    # S18 — Edge case: the fund team's grid explains its own columns too - its Due/Collected count every recorded
    #       payment, verified or not, and the help says so (LPs see the verified basis)
    And the remittance grid headers "Status, Verified, Due Amount, Collected Amount, Payment Date" should have help tooltips

  # S12 — Edge case: long unit words are shortened so the value fits a narrow card (Crores -> Cr, Million -> M, Lakhs -> L)
  # S13 — Edge case: a value without a trailing unit word (a date) is left as it is
  # S14 — Edge case: an html_safe amount stays html_safe after shortening, so its markup is not escaped
  @rack_test
  Scenario: NumberStatsComponent shortens unit words in the amount
    Then the stats card amount "₹383.02 Crores" should render as "₹383.02 Cr"
    And the stats card amount "1.5 Million" should render as "1.5 M"
    And the stats card amount "₹12.5 Lakhs" should render as "₹12.5 L"
    And the stats card amount "Aug 19, 2026" should render as "Aug 19, 2026"
    And the html-safe stats card amount "<b>7</b> Crores" should render bold "7" followed by " Cr"

  # S19 — Edge case: ratio names get a plain-language meaning; a currency variant ("TVPI (USD)") reuses the base text with a
  #       currency note; a custom variant the app can't know ("MOIC no fmv") gets none rather than a wrong one
  @rack_test
  Scenario: Ratio glossary covers standard ratios and their currency variants only
    Then the ratio help for "TVPI" should mention "paid-in"
    And the ratio help for "TVPI (USD)" should mention "not converted"
    And the ratio help for "XIRR (USD)" should mention "Computed in USD"
    And the ratio help for "Gross Portfolio IRR (EUR)" should mention "Computed in EUR"
    And there should be no ratio help for "MOIC no fmv"

  # S20 — Edge case: the Ratios grid name tooltip and the column help show to LPs and the fund team alike
  @rack_test
  Scenario: Ratio name and column help render for investors and the fund team
    Given the fund has a ratio "TVPI" with value "1.5x"
    Then the ratio grid should show help for "TVPI" to an investor and to the fund team
    And the ratio grid header should show column help to an investor and to the fund team

  # S21 — Edge case: portfolio dashboard widgets explain themselves on their title
  @rack_test
  Scenario: Portfolio widget titles carry help
    Then the "FMV %" widget title should carry help
    And a widget without help such as "Agent Chart" should carry none

  # S22 — Edge case: an LP with no units sees why the Units grid is empty, and each column explains itself
  Scenario: LP Units section explains an empty grid and its columns
    Given I login as the investor user
    When I open the "units" section of the fund page as the investor
    Then I should see "No units have been allotted to your folios yet."
    And the "units" section grid headers should have help tooltips

  # S23 — Edge case: ?tab=commitments-tab (the commitment card's Fund Details button) keeps the already-open
  #       Commitments section open instead of toggling it shut
  Scenario: Linking to the open Commitments section keeps it open
    Given I login as the investor user
    When I visit the fund page with tab "commitments-tab"
    Then the "Commitments" section should be open

  # S24 — Edge case: on the fund team's grid Collected counts every recorded payment (Call 3's unverified 150,000 included),
  #       Unverified is the Collected Amount of Verified = No rows, Due is the raw Due Amount total - each a column the fund
  #       team sees (FOR_COMMITMENT_COLUMNS), so the cards still equal the grid
  @rack_test
  Scenario: Fund team remittance totals - recorded basis with Unverified
    Given the LP has these remittances in the fund:
      | call   | call_amount | other_fee | collected | verified | status  |
      | Call 1 | 100000      | 0         | 100000    | true     | Paid    |
      | Call 2 | 200000      | 10000     | 50000     | true     | Overdue |
      | Call 3 | 150000      | 0         | 150000    | false    | Paid    |
      | Call 4 | 50000       | 0         | 80000     | true     | Paid    |
      | Call 5 | 40000       | 0         | 0         | false    | Overdue |
    Then the fund team remittance totals for the LP's commitment should be:
      | called             | 540000 |
      | fees               | 10000  |
      | collected          | 380000 |
      | under_verification | 150000 |
      | due                | 170000 |
      | overdue            | 200000 |
      | overdue_count      | 2      |
    And the fund team remittance totals should equal the totals of the fund team grid columns

  # S25 — Edge case: the fund team sees the cards on the commitment page's Remittances and Distributions tabs, covering the
  #       folio's rows; the remittance cards are on the recorded basis, so an unverified payment shows under Unverified
  # S30 — Edge case: the completed-payments card is worded from the viewer's side - the fund team sees "Paid" for the
  #       figure an LP sees as "Received"
  Scenario: Fund team sees stats cards on the commitment page tabs
    Given the LP has these remittances in the fund:
      | call   | call_amount | other_fee | collected | verified | status  |
      | Call 1 | 100000      | 0         | 100000    | true     | Paid    |
      | Call 2 | 200000      | 10000     | 50000     | false    | Overdue |
    And the LP has these distribution payments in the fund:
      | title    | distribution_date | payment_date | gross  | net   | tax   | completed |
      | Dist Jan | 2026-01-15        | 2026-01-20   | 100000 | 90000 | 10000 | true      |
    And I am signed in as the current user
    When I open the "remittances" tab of the LP's commitment page
    Then the stats cards in "#lp_remittance_stats" should be:
      | subtitle         | amount |
      | Called           | 300000 |
      | Fees             | 10000  |
      | Collected        | 150000 |
      | Unverified       | 50000  |
      | Due              | 160000 |
      | Overdue (1 call) | 160000 |
    When I open the "distributions" tab of the LP's commitment page
    Then the stats cards in "#lp_distribution_stats" should be:
      | subtitle            | amount | date       |
      | Total Distributions | 90000  |            |
      | Paid                | 90000  |            |
      | Last Distribution   | 90000  | 2026-01-20 |

  # S26 — Edge case: units are totalled per unit type, never across types (Series A and Series C are different
  #       instruments); a transfer out (negative quantity) reduces its type's total, as the grid row shows
  @rack_test
  Scenario: Fund unit totals per unit type and Amount
    Given the LP's commitment has these fund units:
      | unit_type | quantity | price | premium |
      | Series A  | 2600     | 10    | 1       |
      | Series A  | -2       | 10    | 1       |
      | Series C  | 5200     | 5     | 0       |
    Then the fund unit totals for the LP's commitment should be:
      | Series A | 2598   |
      | Series C | 5200   |
      | amount   | 54578  |

  # S27 — Edge case: the fund team sees the per-type units and Amount cards on the commitment page's Units tab
  Scenario: Fund team sees fund unit stats cards on the commitment page
    Given the LP's commitment has these fund units:
      | unit_type | quantity | price | premium |
      | Series A  | 100      | 10    | 0       |
      | Series C  | 50       | 2     | 0       |
    And I am signed in as the current user
    When I open the Units tab of the LP's commitment page
    Then the fund unit stats cards should be:
      | subtitle      | value  |
      | Series A held | 100.0  |
      | Series C held | 50.0   |
    And the fund unit Amount card should be "1100"

  # S28 — Edge case: a headline card is the fund-level row with the latest On date for that ratio (an older TVPI is
  #       skipped), Default scenario first on a tie; currency variants ("TVPI (USD)") and non-headline ratios get no card;
  #       ratios the fund doesn't have get no card
  @rack_test
  Scenario: Headline ratio cards pick each ratio's latest fund-level row
    Given the fund has these ratios:
      | name       | display_value | end_date   | scenario |
      | TVPI       | 1.2x          | 2025-03-31 | Default  |
      | TVPI       | 1.5x          | 2025-12-31 | Default  |
      | TVPI       | 1.9x          | 2025-12-31 | Upside   |
      | TVPI (USD) | 1.4x          | 2025-12-31 | Default  |
      | XIRR       | 16.2 %        | 2025-12-31 | Default  |
      | Fund Utilization | 80 %    | 2025-12-31 | Default  |
    Then the headline ratio cards should be "XIRR=16.2 %, TVPI=1.5x"

  # S29 — Edge case: the fund team sees the headline cards on its Ratios tab, under one shared "as of" line
  Scenario: Fund team sees headline ratio cards on the fund's Ratios tab
    Given the fund has these ratios:
      | name | display_value | end_date   | scenario |
      | TVPI | 1.5x          | 2025-12-31 | Default  |
      | DPI  | 0.4x          | 2025-12-31 | Default  |
    And I am signed in as the current user
    When I open the fund team's Ratios tab
    Then I should see the headline ratio cards "TVPI=1.5x, DPI=0.4x"

  # S31 — Edge case: the LP fund page's top card names the completed-payments figure "Received", the same name as the
  #       Distributions section's card, so the two never read as different numbers
  Scenario: LP fund page top card names distributions Received
    Given the LP has these distribution payments in the fund:
      | title    | distribution_date | payment_date | gross  | net   | tax   | completed |
      | Dist Jan | 2026-01-15        | 2026-01-20   | 100000 | 90000 | 10000 | true      |
      | Dist Jun | 2026-06-01        | 2026-06-01   | 40000  | 36000 | 4000  | false     |
    And I login as the investor user
    When I visit the fund page as the investor
    Then the LP fund page top card "Received" should show "90000"
    And the LP fund page top cards should not include "Distributed"

  # FP-P1…P3 (B5c) — the Ratios tab says which payments IRR and TVPI count, marks a folio's DPI / TVPI as net, marks a
  #   tracking-currency multiple as the base figure, and reads right for an IRR stored as "Not defined" (no number change)
  @javascript
  Scenario: Ratios tab labels what each ratio counts, folio net, same-as-base multiples and a Not defined IRR
    Given the fund has a ratio "TVPI" with value "1.5x"
    And the fund has a ratio "TVPI (EUR)" with value "1.5x"
    And the fund has a ratio "XIRR (EUR)" with value "13.80 %"
    And the fund has a one-way IRR "XIRR" shown as "Not defined"
    And I am signed in as the current user
    When I open the fund team's Ratios tab
    Then the Ratios tab should show the note on which payments IRR and TVPI count
    And the Ratios note should say "Investor TVPI, DPI and RVPI count remittances by remittance date"
    And the Ratios grid row "TVPI" for the fund should carry no net badge
    And the Ratios grid row "TVPI (EUR)" should carry the hint "same as INR"
    And the Ratios grid row "XIRR (EUR)" should carry no "same as" hint
    And the Ratios grid row "XIRR" should show "Not defined"
    And the Ratios grid row "XIRR" should explain "up to this date the cash flows go only one way"
    And the headline card "XIRR" should explain "up to this date the cash flows go only one way"
    And the name tooltip of "XIRR" should say "Every remittance payment by its payment date, verified or not"
    And the name tooltip of "TVPI (EUR)" should say "Same as the base-currency figure"
    And the name tooltip of "TVPI (EUR)" should say "XIRR (EUR) and MOIC (EUR) are converted"
    And the name tooltip of "XIRR (EUR)" should say "Computed in EUR"
    And I save a screenshot of the element "#fund-ratios-tab" as "ratio_screen_labels"

  # FP-P2 — the "net" badge is a folio row: the fund team's tab lists fund rows only, so it is checked on the commitment's
  #   own Ratios tab, where the basis note (fund team's tab only) is not shown
  @javascript
  Scenario: A folio's DPI carries the net badge on the commitment's Ratios tab
    Given the fund has a folio ratio "DPI" with value "0.23x"
    And I am signed in as the current user
    When I open the commitment's Ratios tab
    Then the Ratios grid row "DPI" for the folio should carry the badge "net" explaining "Net of tax, expenses and reinvestment"
    And the Ratios tab should show no basis note
    And I save a screenshot of the element "#fund-ratios-tab" as "ratio_folio_net_badge"

  # FP-P3 — a ratio formula that adds entries to TVPI can make the tracking figure differ: no "same as" claim then
  @javascript
  Scenario: A ratio formula on TVPI removes the same-as hint but keeps the tooltip hedge
    Given the fund has a ratio "TVPI" with value "1.5x"
    And the fund has a ratio "TVPI (EUR)" with value "1.5x"
    And the fund has a Folio TVPI numerator formula adding "FMV"
    And I am signed in as the current user
    When I open the fund team's Ratios tab
    Then the Ratios grid row "TVPI (EUR)" should carry no "same as" hint
    And the name tooltip of "TVPI (EUR)" should say "only formula entries are"

  # FP-P1/P2 — the fund wording and the folio wording differ; the commitment page's fund cards use the fund's
  @rack_test
  Scenario: Ratio help wording follows the owner, fund or folio
    Then the ratio help for "TVPI" should mention "verified remittances' collected amount by payment date"
    And the ratio help for "DPI" should mention "completed payments (gross − reinvested)"
    And the folio ratio help for "DPI" should mention "Net of tax, expenses and reinvestment"
    And the folio ratio help for "DPI" should mention "Paid in by remittance date"
    And the folio ratio help for "RVPI" should mention "Paid in by remittance date"
    And the investor ratio help for "DPI" should mention "Net of tax, expenses and reinvestment"
    And the portfolio company ratio help for "IRR" should mention "Buys, sells and stock conversions of the holding or company by date"
    And the portfolio company ratio help for "IRR" should not mention "payment date"
    And the fund ratio help for "TVPI" should not mention "Net of tax"
    And the ratio help for "TVPI (EUR)" should mention "not converted (only formula entries are)"
    And the ratio help for "MOIC (EUR)" should mention "Computed in EUR"
    And the ratio help for "XIRR" should mention "completed or not"
    # B5c review 1/7/8: a Fund-owned IRR is not a portfolio company's; a scenario row claims no recorded payments; Not defined is XIRR's
    And the fund ratio help for "IRR" should mention "Annualised return on the fund's cash flows"
    And the fund ratio help for "IRR" should not mention "Buys, sells"
    And the scenario row ratio help for "TVPI" should mention "scenario's assumed cash flows"
    And the scenario row ratio help for "TVPI" should not mention "verified remittances"
    # A Fund-owned IRR is always a scenario row in practice: fund wording first, then the scenario wording
    And the scenario row ratio help for "IRR" should mention "Annualised return on the fund's cash flows"
    And the scenario row ratio help for "IRR" should mention "scenario's assumed cash flows"
    And the scenario row ratio help for "IRR" should not mention "Buys, sells"
    And a "Not defined" row named "IRR" should not get the XIRR explanation
    And a "Not defined" row named "XIRR (EUR)" should get the XIRR explanation

  # FP-P4 (B5c) — Compute Ratios warns when no investor (folio) entry carries a name the investor ratios read
  @javascript
  Scenario: Compute Ratios warns that no investor has a Portfolio FMV entry and names the similar formula
    Given the fund has a formula named "FMV"
    And the fund has investor entries "Cash In Hand, Net Current Assets"
    And I am signed in as the current user
    When I visit the generate fund ratios page for the fund
    Then the Compute Ratios form should warn that no investor has a "Portfolio FMV" entry
    And the Compute Ratios warning should list the similar names "FMV"
    And the Compute Ratios warning should not mention "Cash In Hand"
    And the Compute Ratios warning should not list "Portfolio Bought"
    And I save a screenshot of the element "#ratio_value_entries_notice" as "compute_ratios_notice"

  # FP-P4 — a Folio-level RVPI formula adds an entry: the warning softens and names the formula
  @rack_test
  Scenario: Compute Ratios softens the warning when a Folio RVPI formula adds entries
    Given the fund has a formula named "Portfolio Bought"
    And the fund has a Folio RVPI numerator formula adding "FMV"
    And I am signed in as the current user
    When I visit the generate fund ratios page for the fund
    Then the Compute Ratios form should warn that no investor has a "Portfolio FMV" entry
    And the Compute Ratios warning should say "unless a ratio formula adds it"
    And the Compute Ratios warning should say "Folio RVPI formula adds FMV"
    And the Compute Ratios warning should say "RVPI only"
    And the Compute Ratios warning should say "RVPI, TVPI and XIRR will count no value"
    And the Compute Ratios warning should not list "Portfolio Bought"

  # B5c: a Folio XIRR add_cashflow formula also supplies value to the XIRR, so the warning names it
  @rack_test
  Scenario: Compute Ratios softens the warning when a Folio XIRR cash flow formula adds entries
    Given the fund has a Folio XIRR cash flow formula adding "FMV"
    And I am signed in as the current user
    When I visit the generate fund ratios page for the fund
    Then the Compute Ratios form should warn that no investor has a "Portfolio FMV" entry
    And the Compute Ratios warning should say "unless a ratio formula adds it"
    And the Compute Ratios warning should say "Folio XIRR formula adds FMV as cash flows"
    And the Compute Ratios warning should say "XIRR only"

  # B5c review 5: the bare name "Cash" is offered for Cash In Hand; "Cash master" is not
  @rack_test
  Scenario: Compute Ratios offers a formula named exactly Cash as the similar name for Cash In Hand
    Given the fund has a formula named "Cash"
    And the fund has a formula named "Cash master"
    And the fund has investor entries "Portfolio FMV, Net Current Assets"
    And I am signed in as the current user
    When I visit the generate fund ratios page for the fund
    Then the Compute Ratios form should warn that no investor has a "Cash In Hand" entry
    And the Compute Ratios warning should list the similar names "Cash"
    And the Compute Ratios warning should not list "Cash master"

  @rack_test
  Scenario: Compute Ratios shows no warning when investors have all three entries
    Given the fund has investor entries "Portfolio FMV, Cash In Hand, Net Current Assets"
    And I am signed in as the current user
    When I visit the generate fund ratios page for the fund
    Then the Compute Ratios form should show no value entries warning

  # FP-P4 — the warning is about folio entries only: a fund-level "Portfolio FMV" entry does not count
  @rack_test
  Scenario: A fund-level entry does not silence the Compute Ratios warning
    Given the fund has a fund-level entry "Portfolio FMV"
    And I am signed in as the current user
    When I visit the generate fund ratios page for the fund
    Then the Compute Ratios form should warn that no investor has a "Portfolio FMV" entry
