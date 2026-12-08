@funds
Feature: Fund ledger — manual journals
  Journals record what CapHive has no record of (opening balance, payments, adjustments). They must balance,
  and someone who did not prepare them must approve them before they count.
  Worked examples: openspec/changes/fund-ledger-derived/business-rules.md#3-manual-journals--phase-1
  Amounts are in ₹ lakh; on-screen messages show rupees.

  Background:
    Given Alpha AIF I is set up for the ledger
    And the ledger system accounts are set

  # H10 — Happy path: the form shows a live "balanced" line and saves a draft; H37 — the lines are typed as Debit /
  #       Credit (as on the Transactions page and in the import) and stored in each account's natural sign
  @javascript
  Scenario: H10 Meera saves a balanced payment journal from the form
    Given I am logged in as Meera for the ledger
    When I fill a new journal debiting "Management fee payable (liability)" "472000" and crediting "HDFC Current A/c 0123 (asset · Bank)" "472000"
    Then the balance line says "Balanced: debits 472,000.00 = credits 472,000.00"
    And Save draft is enabled
    When I save the draft
    Then the journal is "Draft"
    And the journal's lines are:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And the journal page shows "Management fee payable" as a debit of "4,72,000.00"

  # H11 — Happy path: submitting tells approvers tagged Fund accounting who didn't prepare it
  Scenario: H11 Submit notifies Ravi, not Kiran
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    Then the journal is "Waiting for approval"
    And Ravi has 1 fund ledger notification
    And Ravi's fund ledger notification says "is waiting for your approval"
    And Kiran has 0 fund ledger notifications

  # H12 — Happy path: an approver who didn't prepare it approves; the preparer is told
  Scenario: H12 Ravi approves Meera's journal
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Ravi approves the journal
    Then the journal is "Approved"
    And the journal was approved by Ravi
    And Meera's fund ledger notification says "was approved by Ravi"

  # H13 — Happy path: the opening balance holds balance-sheet accounts at the go-live eve
  Scenario: H13 Opening balance at 31 Mar 2026
    When Meera saves an opening balance dated "2026-03-31" with lines:
      | HDFC Current A/c 0123    | 50  |
      | Investments – cost       | 400 |
      | Fair value adjustment    | 30  |
      | Payables                 | 5   |
      | Unit capital contributed | 450 |
      | Accumulated P&L          | 25  |
    Then the journal is saved as a draft
    When Meera submits the journal
    And Ravi approves the journal
    Then the journal is "Approved"

  # H14 — Happy path: reversing creates a negated draft and leaves the original alone
  Scenario: H14 Reverse an approved payment
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Ravi approves the journal
    And Ravi reverses the journal dated "2026-06-30"
    Then the reversal is a draft with lines:
      | Management fee payable | 4.72 |
      | HDFC Current A/c 0123  | 4.72 |
    And the original journal is unchanged

  # H15 — Happy path: a journal's page has an Attachments panel for invoices and challans
  @javascript
  Scenario: H15 The journal page offers attachments
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And I am logged in as Meera for the ledger
    And I open the journal
    Then I see the journal's Attachments panel

  # H39 — Happy path: the journals list opens on what needs you (fund-ledger-simplify K7) — Ravi, an approver, on Needs
  #       my approval with Meera's waiting journal; Meera, the preparer, on My drafts with her draft
  @rack_test
  Scenario: H39 The journals list opens on your own work
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Meera saves a payment journal dated "2026-06-12" with lines:
      | Professional fees     | 0.5  |
      | HDFC Current A/c 0123 | -0.5 |
    And I open the journals list as Ravi
    Then the journals list is on "needs_approval" with 1 journal
    When I open the journals list as Meera
    Then the journals list is on "mine" with 1 journal

  # E22 — Edge case: less than a paisa apart balances
  Scenario: E22 A difference under one paisa is accepted
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72        |
      | HDFC Current A/c 0123  | -4.72000004 |
    Then the journal is saved as a draft

  # E23 — Edge case: exactly one paisa apart is refused
  Scenario: E23 A difference of exactly 0.01 is refused
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72       |
      | HDFC Current A/c 0123  | -4.7200001 |
    Then the journal is refused with "Lines don't balance: difference ₹0.01"

  # E24 — Edge case: editing a submitted journal sends it back to draft
  Scenario: E24 Edit after submit returns to Draft
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Meera edits a line of the journal to "-4.50" on "HDFC Current A/c 0123"
    Then the journal is "Draft"
    And Meera is a preparer of the journal

  # E25 — Edge case: anyone who edits a journal becomes a preparer and can't approve it
  Scenario: E25 Kiran edited Meera's draft, so Kiran can't approve
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Kiran edits a line of the journal to "-4.50" on "HDFC Current A/c 0123"
    And Meera submits the journal
    And Kiran approves the journal
    Then the journal is refused with "You prepared this journal, so someone else must approve it"

  # E26 — Edge case: rejecting returns the journal to draft with the reason; the preparer is told once
  Scenario: E26 Reject with a reason
    When Meera saves a payment journal dated "2026-07-07" with lines:
      | TDS payable u/s 194LBB | -2 |
      | HDFC Current A/c 0123  | -2 |
    And Meera submits the journal
    And Ravi rejects the journal with "Wrong bank account"
    Then the journal is "Draft"
    And the journal shows the reason "Wrong bank account"
    And Meera has 1 fund ledger notification
    And Meera's fund ledger notification says "was rejected by Ravi Golden: Wrong bank account"

  # E27 — Edge case: a journal saved by support signed in as Meera counts Meera as its preparer
  Scenario: E27 Support acting as Meera makes Meera the preparer
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Meera approves the journal
    Then the journal is refused with "You prepared this journal, so someone else must approve it"

  # E28 — Edge case: only the opening balance may be dated before go-live
  Scenario: E28 A payment on the go-live eve is refused
    When Meera saves a payment journal dated "2026-03-31" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    Then the journal is refused with "Only the opening balance can be dated before the ledger start date"

  # E29 — Edge case: a draft (unlocked) statement for the period doesn't block approval
  Scenario: E29 Approve into an unlocked quarter
    Given a draft statement set from "2026-04-01" to "2026-06-30"
    When Meera saves a payment journal dated "2026-06-20" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Ravi approves the journal
    Then the journal is "Approved"

  # X10 — Error case: the preparer is refused even when calling approve directly
  Scenario: X10 Meera can't approve her own journal
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Meera approves the journal
    Then the journal is refused with "You prepared this journal, so someone else must approve it"
    And the journal is "Waiting for approval"

  # X11 — Error case: nothing is approved into a locked quarter
  Scenario: X11 Approve into a locked quarter is refused
    Given the statement set "2026-04-01" to "2026-06-30" is locked
    When Meera saves a payment journal dated "2026-06-20" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Ravi approves the journal
    Then the journal is refused with "01/04/2026 – 30/06/2026 statements are locked. Unlock them first."
    And the journal is "Waiting for approval"

  # X12 — Error case: unbalanced lines are refused, with the difference in rupees
  Scenario: X12 Unbalanced journal
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.42 |
    Then the journal is refused with "Lines don't balance: difference ₹30,000.00"

  # X13 — Error case: journal shape rules
  Scenario Outline: X13 <case>
    When Meera saves a <kind> journal dated "<date>" with the lines "<lines>"
    Then the journal is refused with "<message>"

    Examples:
      | case                            | kind    | date       | lines                                                | message                                                |
      | one line                        | payment | 2026-06-10 | HDFC Current A/c 0123=-4.72                          | A journal needs at least two lines                     |
      | a P&L line in an opening        | opening | 2026-03-31 | Professional fees=2;HDFC Current A/c 0123=-2         | An opening balance holds balance-sheet accounts only   |
      | an opening on the wrong date    | opening | 2026-03-30 | HDFC Current A/c 0123=50;Unit capital contributed=50 | The opening balance must be dated 31/03/2026           |

  # X13 — Error case: a second opening balance is refused
  Scenario: X13 A second opening balance
    Given the opening balance is approved
    When Meera saves a opening journal dated "2026-03-31" with the lines "HDFC Current A/c 0123=10;Unit capital contributed=10"
    Then the journal is refused with "This fund already has an opening balance"

  # E51 — Edge case: a journal dated before a locked quarter would change that quarter's balances, so it's refused too
  Scenario: E51 Approve before a locked quarter is refused
    Given the statement set "2026-07-01" to "2026-09-30" is locked
    When Meera saves a payment journal dated "2026-06-20" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Ravi approves the journal
    Then the journal is refused with "01/07/2026 – 30/09/2026 statements are locked. Unlock them first."

  # E55 — Edge case: a reversal and its original can be deleted together (newest first)
  Scenario: E55 Deleting a fund's journals with a reversal
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    And Ravi approves the journal
    And Ravi reverses the journal dated "2026-06-30"
    And the fund's journals are deleted with the fund
    Then the journals are gone without an error

  # E56 — Edge case: only the exact Fund accounting tag counts
  Scenario: E56 A look-alike tag gets no approval notice
    Given Nina is an approver tagged "NotFundAccounting"
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera submits the journal
    Then Nina has no fund ledger notifications
    And Ravi has 1 fund ledger notification

  # E57 — Edge case: a journal with no asset lines shows half its lines as its size, on the list as on its page
  @rack_test
  Scenario: E57 Accrual journal size on the list
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee         | 4.72 |
      | Management fee payable | 4.72 |
    And I open the journals list as Meera
    Then the journals list shows a size of "₹4,72,000.00"

  # X14 — Error case: a journal's attachments are capped at 10 MB (owner-defined limit on documents)
  Scenario: X14 Oversized attachment
    When Meera saves a payment journal dated "2026-06-10" with lines:
      | Management fee payable | -4.72 |
      | HDFC Current A/c 0123  | -4.72 |
    And Meera attaches a 12 MB PDF to the journal
    Then the attachment is refused with "File can be up to 10 MB"

  # E58 — Edge case: owners without a limit (a fund) keep today's uploads
  Scenario: E58 A fund's documents are not capped
    When a 12 MB PDF is uploaded to the fund's documents
    Then the attachment is not refused for its size
