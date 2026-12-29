# Restructuring a loan (openspec/changes/debt-fund-management/phase4-restructure.md): forgive part of it, add unpaid interest to
# it, or swap part for shares. Only the loans' own tables, which nobody uses yet; no portfolio table changes.
class AddRestructuringToLoans < ActiveRecord::Migration[8.1]
  def change
    change_table :loan_credit_decisions, bulk: true do |t|
      # forgive, add or swap; empty for every other kind
      t.string :choice, limit: 10
      # What was typed, the figures shown, and how the loan looked when it was sent
      t.json :details
      # When whoever asked was told that the loan has changed since, so they are told once
      t.datetime :out_of_date_at
      # The line made for the swapped shares. An empty one may be deleted once the swap is undone
      t.references :share_instrument, foreign_key: { to_table: :investment_instruments, on_delete: :nullify }
    end

    change_table :loan_receipts, bulk: true do |t|
      # Unpaid interest that became part of the loan
      t.decimal :added_principal_cents, precision: 20, scale: 2, null: false, default: 0
      # The restructure that made this row, when no money came in
      t.references :loan_credit_decision, foreign_key: true
    end

    # non_cash_cents: the part of a payment settled without money, so it is never shown as received
    change_table :loan_dues, bulk: true do |t|
      t.decimal :non_cash_cents, precision: 20, scale: 2, null: false, default: 0
      # Which part of the interest is earned from which day, when something changed inside the period: [[date, interest, pik], …].
      # Empty for almost every payment: all of it is earned evenly over the period
      t.json :earned_from
    end
  end
end
