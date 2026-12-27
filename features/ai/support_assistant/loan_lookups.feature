# debt-fund-management, phase 7 — the Support Assistant answers questions about loans from the same lookups an outside AI
# client uses (features/api/mcp_loan_tools.feature), and says nothing about loans to a firm that has none.
# Worked examples: openspec/changes/debt-fund-management/phase7-assistant.md § 5
@support_assistant @ai @debt
Feature: Support Assistant answers questions about loans

  Background:
    Given today is "2027-03-31"
    And "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on

  # H-MB, H-MG — Happy path: a payment, an overdue figure and a refused action, each read from the record and logged
  Scenario: H-MA H-MB H-MG A question about an overdue loan
    Given Golden Angels Fund I lends to borrowers
    And Kaveri has its sample loan
    And the model will look up "load_skill" with:
      """
      {"skill_name": "loans"}
      """
    And the model will ask the loan lookup "list_loan_payments" with:
      | borrower | Kaveri  |
      | status   | overdue |
    And the model will ask the loan lookup "explain_loan_payment" with:
      | loan   | Kaveri Logistics |
      | due_on | 2027-02-14       |
    And the model will ask the loan lookup "why_no_loan_action" with:
      | loan   | Kaveri Logistics |
      | action | write_off        |
    And the model will ask the loan lookup "why_no_loan_action" with:
      | purchase | Kaveri Logistics |
      | action   | edit_purchase    |
    And the model will answer "Kaveri Logistics owes ₹24.00 lakh, 45 days late."
    When Meera asks the Support Assistant "Why does Kaveri owe ₹24.00 lakh, and why can't I write it off?"
    Then the model's instructions mention loans
    And the lookup "load_skill" returned "Step 2 — explain a payment"
    And the lookup "list_loan_payments" returned "Kaveri Logistics"
    And the lookup "explain_loan_payment" returned "nothing_received"
    And the lookup "why_no_loan_action" returned "Only a loan in default can be written off. Mark it as Default first"
    And the lookup "why_no_loan_action" returned "created by a loan draw"
    And the Support Assistant answers "Kaveri Logistics owes ₹24.00 lakh, 45 days late."
    And the read log has:
      | tool                 | outcome | reason | flagged |
      | list_loan_payments   | ok      |        | no      |
      | explain_loan_payment | ok      |        | no      |
      | why_no_loan_action   | ok      |        | no      |
      | why_no_loan_action   | ok      |        | no      |

  # X-MC — Error: for a firm without debt funds the assistant is exactly as it was
  Scenario: X-MC A firm without loans hears nothing about them
    Given the model will look up "list_loans"
    And the model will answer "I can't look up those records for you here."
    When Meera asks the Support Assistant "Which loans are overdue?"
    Then the model was not offered "list_loans, get_loan, list_loan_payments, explain_loan_payment, list_loan_receipts, get_loan_income, list_loan_attention, get_loan_period_close, get_fund_borrowing, why_no_loan_action"
    And the model's instructions and guides say nothing about loans
    And the lookup "list_loans" returned "unavailable tool"
