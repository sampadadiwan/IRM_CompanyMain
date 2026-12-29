# debt-fund-management, phase 7 — what an AI client can ask about a debt fund's loans. Called over /mcp with a bearer
# token, as an outside AI client calls them; the Support Assistant uses the same lookups (features/ai/support_assistant/
# loan_lookups.feature). Every figure is the one the loan screens show.
# Worked examples: openspec/changes/debt-fund-management/phase7-assistant.md § 5
@api @ai @debt
Feature: MCP lookups for a debt fund's loans

  Background:
    Given today is "2027-03-31"
    And Alpha Capital lends from Alpha Credit Fund I

  # H-MA — Happy path: which loans are overdue. ₹24.00 lakh of Kaveri's was due on 14/02/2027, 45 days ago
  # H-MB — Happy path: why it owes that
  Scenario: H-MA H-MB An overdue loan, and why its payment is that amount
    Given the Alpha Credit Fund loans
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "list_loans" with:
      | fund     | Alpha Credit Fund I |
      | status   | overdue             |
      | borrower | Kaveri              |
    Then the loan answer has:
      | total_count           | 1                |
      | loans.0.borrower      | Kaveri Logistics |
      | loans.0.overdue       | INR 2400000.00   |
      | loans.0.days_late     | 45               |
      | loans.0.rate          | 16%              |
      | loans.0.outstanding   | INR 60000000.00  |
      | totals.0.overdue      | INR 2400000.00   |
    When the MCP client asks "list_loan_payments" with:
      | fund   | Alpha Credit Fund I |
      | status | overdue             |
    # Orion has three unpaid payments of ₹18.00 lakh, all older than Kaveri's or later: oldest first
    Then the loan answer has:
      | total_count          | 4                |
      | payments.0.borrower  | Orion Textiles   |
      | payments.0.due_on    | 2026-09-12       |
      | payments.0.days_late | 200              |
      | totals.0.still_owed  | INR 7800000.00   |
    When the MCP client asks "explain_loan_payment" with:
      | loan   | Kaveri Logistics |
      | due_on | 2027-02-14       |
    Then the loan answer has:
      | payments.0.total            | INR 2400000.00   |
      | payments.0.what_for         | Interest         |
      | payments.0.money_lent       | INR 60000000.00  |
      | payments.0.rate_a_year      | 16%              |
      | payments.0.interest_from    | 2026-11-14       |
      | payments.0.interest_to      | 2027-02-14       |
      | payments.0.nothing_received | true             |
      | payments.0.still_owed       | INR 2400000.00   |
      | payments.0.state            | Overdue          |
      | payments.0.days_late        | 45               |
    And the loan answer has no "payments.0.changed_part_way"

  # H-MC — Happy path: ₹23.88 lakh earned in January to March, though nothing was received
  Scenario: H-MC What one loan earned this quarter, by month
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "get_loan_income" with:
      | loan      | Kaveri Logistics |
      | from_date | 2027-01-01       |
      | to_date   | 2027-03-31       |
    Then the loan answer has:
      | months.0.month | 2027-01 |
      | months.1.month | 2027-02 |
      | months.2.month | 2027-03 |
    And "total.earned" in the loan answer includes "INR 2388"
    And the loan answer has no "total.interest_and_fees_received"
    # The whole fund, as in the loan report
    When the MCP client asks "get_loan_income" with:
      | fund      | Alpha Credit Fund I |
      | from_date | 2027-01-01          |
      | to_date   | 2027-03-31          |
    Then "total.earned" in the loan answer includes "INR 2388"
    And the loan answer has:
      | loans.0.borrower  | Kaveri Logistics |
      | to_explain.0.what | Overdue on 31/03/2027 |

  # H-MD — Happy path: the same list as the Overview, read from the screen itself
  Scenario: H-MD What needs attention is what the Overview shows
    Given the Alpha Credit Fund loans
    And I am working on loans as Meera
    And Alpha Capital can be asked over MCP, by Meera
    When I open the loans Overview
    And the MCP client asks "list_loan_attention" with:
      | fund | Alpha Credit Fund I |
    Then the loan answer lists the Overview's rows, in its order

  # H-ME — Happy path: what stops the close, and where to fix it
  Scenario: H-ME Why the quarter can't be closed
    Given the three loans of the quarter, with no value for Orion
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "get_loan_period_close" with:
      | fund | Alpha Credit Fund I |
    Then the loan answer has:
      | period            | Jan–Mar 2027                |
      | status            | Not sent for approval       |
      | can_be_sent       | false                       |
      | stopped_by.0.what | Orion Textiles needs a value |
      | loans.0.borrower  | Kaveri Logistics            |
    And "stopped_by.0.view_link" in the loan answer includes "/loan_period_closes/values"
    When the MCP client asks "get_loan_period_close" with:
      | fund      | Alpha Credit Fund I |
      | period_to | 2027-02-15          |
    Then the loan lookup is refused, naming "No period to close ends on 2027-02-15"

  # H-ME — Happy path: once it is sent, whom it waits for
  Scenario: H-ME A close that waits for an approver, and one that is closed
    Given the three loans of the quarter
    And Anita has sent the close for approval
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "get_loan_period_close" with:
      | fund | Alpha Credit Fund I |
    Then the loan answer has:
      | status  | Waiting for approval |
      | sent_by | Anita Das            |
    And "waiting_for" in the loan answer includes "Approver role"

  # H-MF — Happy path: ₹2.00 cr of ₹5.00 cr drawn 27 days ago
  Scenario: H-MF How much of the bank line is used
    Given the fund has the "INR" facility "HDFC Bank" of 50000000
    And 20000000 was drawn from "HDFC Bank" on "2027-03-04", to repay by "2027-04-15"
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "get_fund_borrowing" with:
      | fund | Alpha Credit Fund I |
    Then the loan answer has:
      | limit                            | INR 50000000.00 |
      | drawn                            | INR 20000000.00 |
      | available                        | INR 30000000.00 |
      | facilities.0.lender              | HDFC Bank       |
      | facilities.0.draws.0.days_borrowed | 27            |
      | facilities.0.draws.0.repay_by    | 2027-04-15      |

  # H-MG — Happy path: the reason is the one on the loan's own menu
  # X-MD — Error: an unknown action or status is refused, naming the allowed ones
  Scenario: H-MG X-MD Why a loan can't be written off
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | write_off        |
    Then the loan answer has:
      | action      | Write off                                                             |
      | can_be_done | false                                                                 |
      | reasons     | Only a loan in default can be written off. Mark it as Default first   |
    And the reason is the one on the loan's Actions menu
    When the MCP client asks "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | default          |
    Then the loan answer has:
      | can_be_done | true                         |
      | message     | Nothing on this loan stops it |
    When the MCP client asks "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | forgive          |
    Then the loan lookup is refused, naming "action must be one of: draw, receipt, change_terms, watch, default"
    When the MCP client asks "list_loans" with:
      | status | late |
    Then the loan lookup is refused, naming "status must be one of: overdue, in_default, watch"
    When the MCP client asks "list_loan_payments" with:
      | from_date | next month |
    Then the loan lookup is refused, naming "YYYY-MM-DD"
    When the MCP client asks "list_loans" with:
      | borrower | Kaveree |
    Then the loan lookup is refused, naming "No loan here has a borrower named"

  # H-MG — Happy path: a draw, a receipt, a date in a closed period, and a purchase the loan made
  Scenario: H-MG Why money can't be lent or received, or a loan's purchase changed
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | draw             |
    # The whole ₹6.00 cr has been lent
    Then "reasons" in the loan answer includes "is left to draw"
    When the MCP client asks "why_no_loan_action" with:
      | purchase | Kaveri Logistics |
      | action   | edit_purchase    |
    Then the loan answer has:
      | borrower    | Kaveri Logistics                                                                |
      | can_be_done | false                                                                           |
      | reasons     | This purchase was created by a loan draw, so it can't be edited or deleted here |
    And "what_to_do" in the loan answer includes "choose Correct beside the draw"
    When the MCP client asks "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | delete_loan      |
    Then "reasons" in the loan answer includes "Money has been lent on this loan"
    Given Jan–Mar 2027 is closed
    When the MCP client asks "why_no_loan_action" with:
      | loan    | Kaveri Logistics |
      | action  | receipt          |
      | on_date | 2027-03-15       |
    Then "reasons" in the loan answer includes "falls in a closed period"
    And no loan lookup changed anything

  # E-MA — Edge case: a dollar loan in a rupee fund stays in dollars, with the currency beside each amount
  Scenario: E-MA A dollar loan in a rupee fund
    Given Harbor Freight owes a dollar loan lent in two draws
    And Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "get_loan" with:
      | loan | Harbor Freight |
    Then the loan answer has:
      | borrower                       | Harbor Freight |
      | position.lent                  | USD 1000000.00 |
      | position.left_to_draw          | USD 0.00       |
      | draws.0.amount                 | USD 600000.00  |
      | draws.1.lent_on                | 2026-12-14     |
      | terms.rate                     | 12%            |
    And "terms.in_words" in the loan answer includes "The fund lends up to"
    And "holding.value" in the loan answer includes "USD"
    And "holding.value_in_fund_currency" in the loan answer includes "INR"
    And that lookup runs at most 20 database queries
    # One total per currency, never one of both
    When the MCP client asks "list_loans" with:
      | fund | Alpha Credit Fund I |
    Then "totals" in the loan answer includes "USD"
    And "totals" in the loan answer includes "INR"
    And the loan answer has:
      | total_count | 2 |

  # E-MB — Edge case: ₹2.00 cr back on 20/04 takes 24 of the 89 days off the payment of 14/05: 24.00 − 2.16 = 21.84
  Scenario: E-MB A payment changed by an early repayment lists its parts
    Given Kaveri has its sample loan
    And the first 1 payments are paid
    And today is "2027-04-20"
    And 20000000 rupees came in from Kaveri on "2027-04-20", as an early repayment
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "explain_loan_payment" with:
      | loan   | Kaveri Logistics |
      | due_on | 2027-05-14       |
    Then "payments.0.total" in the loan answer includes "INR 2184"
    And the loan answer has:
      | payments.0.changed_part_way.0.from     | 2027-02-14                         |
      | payments.0.changed_part_way.0.interest | INR 2400000.00                     |
      | payments.0.changed_part_way.0.because  | On what was owed at the start      |
      | payments.0.changed_part_way.1.from     | 2027-04-20                         |
      | payments.0.changed_part_way.1.because  | Part of the loan was repaid early  |
      | payments.0.first_agreed_total          | INR 2400000.00                     |
    And "payments.0.changed_part_way.1.interest" in the loan answer includes "INR -215"
    When the MCP client asks "explain_loan_payment" with:
      | loan   | Kaveri Logistics |
      | due_on | 2027-05-01       |
    Then the loan lookup is refused, naming "2027-05-14"

  # E-MC — Edge case: a fund without loans says so, whether its switch is off or it has only not lent yet
  Scenario: E-MC A fund without loans
    Given Kaveri has its sample loan
    And Alpha Growth Fund is an equity fund of the same firm, holding 10000000 of "Kaveri Logistics"
    And a feeder fund "Alpha Feeder" of Alpha Credit Fund I
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "list_loans" with:
      | fund | Alpha Growth Fund |
    Then the loan lookup is refused with "Alpha Growth Fund has no loans"
    When the MCP client asks "get_loan_period_close" with:
      | fund | Alpha Growth Fund |
    Then the loan lookup is refused with "Alpha Growth Fund has no loans"
    Given Alpha Growth Fund's loans are switched on
    When the MCP client asks "list_loan_attention" with:
      | fund | Alpha Growth Fund |
    Then the loan lookup is refused with "Alpha Growth Fund has no loans"
    # A feeder's loans are its master's, as its own page says
    When the MCP client asks "list_loans" with:
      | fund | Alpha Feeder |
    Then the loan lookup is refused, naming "Its master fund holds them: Alpha Credit Fund I"

  # E-MD — Edge case: more rows than the limit
  Scenario: E-MD A cut list gives the true count
    Given Kaveri has its sample loan
    And the fund has 7 loans like it
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "list_loans" with:
      | limit | 3 |
    Then the loan answer has:
      | total_count          | 7                |
      | shown                | 3                |
      | totals.0.outstanding | INR 420000000.00 |
    And "note" in the loan answer includes "Only 3 of 7 are shown"

  # Receipts: what each settled, and one that was reversed. Never a total to add to the portfolio income
  Scenario: What a borrower paid, with a reversed receipt marked
    Given Kaveri has its sample loan
    And 1000000 rupees came in from "Kaveri Logistics" on "2027-03-01", with the reference "UTR 881"
    And the last receipt was reversed, because "Paid by another borrower"
    And 2400000 rupees came in from "Kaveri Logistics" on "2027-03-05", with the reference "UTR 902"
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "list_loan_receipts" with:
      | loan | Kaveri Logistics |
    Then the loan answer has:
      | total_count                          | 2                        |
      | totals.0.cash                        | INR 2400000.00           |
      | receipts.0.reference                 | UTR 902                  |
      | receipts.0.settled.0.payment_due_on  | 2027-02-14               |
      | receipts.0.settled.0.interest        | INR 2400000.00           |
      | receipts.1.reversed.reason           | Paid by another borrower |
      | receipts.1.reversed.by               | Meera Iyer               |
    And the loan answer has no "receipts.0.reversed"

  # What a loan carries beside its figures: a breached covenant, a decision, a charge, and a sale made by its receipt
  Scenario: A covenant, a credit decision, a charge and a locked sale
    Given Kaveri has its sample loan
    And the first 1 payments are paid
    And the loan of "Kaveri Logistics" has the covenant "Net debt" of at most 4.0 from "2027-03-31", with 15 days to fix a breach
    And 4.3 was recorded for the covenant "Net debt"
    And the borrower owes a charge of 50000 on "2027-03-20"
    And 1000000 rupees came in from Kaveri on "2027-03-25", as an early repayment
    And "Kaveri Logistics" is in default from "2027-03-31"
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "get_loan" with:
      | loan | Kaveri Logistics |
    Then the loan answer has:
      | credit_status               | In default |
      | covenants.0.name            | Net debt   |
      | covenants.0.state           | Breach     |
      | covenants.0.limit           | At most 4.0x |
      | covenants.0.latest_result   | 4.3x       |
      | credit_decisions.0.decision | Default    |
      | credit_decisions.0.status   | Approved   |
      | credit_decisions.0.decided_by | Rahul Rao |
    And "what_that_means" in the loan answer includes "interest counts as income only when it is received"
    And "credit_decisions.0.interest_taken_out_of_income" in the loan answer includes "INR"
    And "interest_not_counted_from" in the loan answer includes "2027-03-31"
    When the MCP client asks "explain_loan_payment" with:
      | loan   | Kaveri Logistics |
      | due_on | 2027-03-20       |
    Then "payments.0.charge_type" in the loan answer includes "fee"
    And the loan answer has no "payments.0.interest_from"
    # Kaveri's early repayment sold part of the fund's holding
    When the MCP client asks "why_no_loan_action" with:
      | sale   | Kaveri Logistics |
      | action | edit_sale        |
    Then "reasons" in the loan answer includes "This sale was created by a loan receipt"
    And "what_to_do" in the loan answer includes "choose Reverse beside the receipt"
    When the MCP client asks "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | default          |
    Then "reasons" in the loan answer includes "This loan is already in default"
    When the MCP client asks "list_loans" with:
      | status | in_default |
    Then the loan answer has:
      | total_count | 1 |

  # A floating loan whose rate hasn't been published yet: no amount is made up
  Scenario: A payment that waits for its rate
    Given "Harbor Freight" has the approved loan "Floating loan" of 10000000 from "2027-01-01" to "2030-01-01" on SOFR plus 5.5
    And 10000000 was lent on "2027-01-01"
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "list_loan_payments" with:
      | loan | Harbor Freight |
    Then the loan answer has:
      | payments.0.state | Waiting for rate |
    And the loan answer has no "payments.0.total"
    When the MCP client asks "get_loan" with:
      | loan | Harbor Freight |
    Then the loan answer has:
      | position.next_due | Waiting for rate |

  # The lookups that take any record take a loan too
  Scenario: History, notes and tasks of a loan
    Given Kaveri has its sample loan
    And Meera wrote the note "Asked for a site visit" on the Kaveri loan
    And the Kaveri loan has a task "Call the borrower"
    And Alpha Capital can be asked over MCP, by Meera
    When the MCP client asks "list_record_history" about the Kaveri loan
    Then the tool result names "Loan"
    When the MCP client asks "list_notes" about the Kaveri loan
    Then the tool result names "Asked for a site visit"
    When the MCP client asks "list_tasks" about the Kaveri loan
    Then the tool result names "Call the borrower"
    When the MCP client asks "get_workflow_status" about the Kaveri loan
    Then the tool result names "No workflow is running"

  # X-MB — Error: another firm's loan reads as a number that doesn't exist
  Scenario: X-MB Another firm finds nothing
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    And Vikram, of another firm that lends too, uses the MCP client
    Then all ten loan lookups are offered
    And every loan lookup refuses the Kaveri loan and its fund, naming nobody
    When the MCP client asks for a loan number that does not exist
    Then the refusal reads the same as for the loan of "Kaveri Logistics"
    When the MCP client asks "list_record_history" about the Kaveri loan
    Then the loan lookup is refused, naming "not found or no access"

  # X-MA — Error: an investor and an advisor are offered nothing, whatever their firm's switches
  Scenario: X-MA An investor and an advisor get nothing about loans
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    And Leela, an investor in the fund whose own firm has debt funds, uses the MCP client
    Then no loan lookup is offered, and calling one by name is an unknown tool
    When the MCP client asks "list_record_history" about the Kaveri loan
    Then the loan lookup is refused, naming "not found or no access"
    Given Asha, an advisor working inside Alpha Capital, uses the MCP client
    Then no loan lookup is offered, and calling one by name is an unknown tool
    When the MCP client asks "list_record_history" about the Kaveri loan
    Then the loan lookup is refused, naming "not found or no access"
    And the LP assistant can read no loan or borrowing table

  # X-MC — Error: the firm's switch, and the user's access to Funds
  Scenario: X-MC Without debt funds, or without Funds, nothing is offered
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    Then all ten loan lookups are offered
    Given the user Meera has no access to Funds
    Then no loan lookup is offered, and calling one by name is an unknown tool
    Given Alpha Capital can be asked over MCP, by Rahul
    And Alpha Capital's debt funds switch is off
    Then no loan lookup is offered, and calling one by name is an unknown tool
    When the MCP client asks "list_record_history" about the Kaveri loan
    Then the loan lookup is refused, naming "not found or no access"

  # Staff who can only look read everything, and are told they can't change it
  Scenario: Read-only staff can ask, and hear that they can't change a loan
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    And Dev, who can see the fund but not edit it, uses the MCP client
    When the MCP client asks "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | receipt          |
    Then the loan answer has:
      | can_be_done | false                            |
      | reasons     | You need edit access to this fund |

  # Design § 7: a list costs the same for a few loans and for many
  Scenario: Each list takes the same number of queries however many loans there are
    Given Kaveri has its sample loan
    And Alpha Capital can be asked over MCP, by Meera
    Then these loan lookups take the same number of queries for 2 loans and for 14:
      | lookup              | with                                       |
      | list_loans          | {}                                         |
      | list_loans          | {"fund_id": "the fund", "status": "overdue"} |
      | list_loan_payments  | {}                                         |
      | list_loan_receipts  | {}                                         |
      | list_loan_attention | {"fund_id": "the fund"}                    |
      | get_loan_income     | {"fund_id": "the fund"}                    |
      | get_loan_period_close | {"fund_id": "the fund"}                  |
