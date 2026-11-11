# Amounts in fund-ledger messages (journal balance, Balance check note, cash check) formatted like the statements
# around them — the app's own currency formatting (₹30,28,000.00 for INR), not a plain Western grouping.
module FundLedgerFormat
  module_function

  def money(cents, currency)
    ApplicationController.helpers.money_to_currency(Money.new(cents.to_d.abs, currency), {}, true, decimals: 2)
  end
end
