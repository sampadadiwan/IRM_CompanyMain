# Steps for features/funds/ledger/allocate_ledger_account.feature -- the AllocateLedgerAccount and
# AllocateLedgerAccountIndividual rule types, which allocate GL journal lines to investors.
# Reuses the allocation run checks steps (folios, formulas, "the Allocation Run ... is created") and the
# financial statement steps ("the fund has statement accounts:").

# | date | status | kind | account | amount | description |
# Each journal posts `amount` to `account` and the same amount to the balancing "Bank" account, so it is a balanced
# journal. Rows are written directly in the status given: the maker-checker flow is covered in the fund ledger features.
Given('the fund has GL journals:') do |table|
  bank = FinancialStatementAccount.find_or_create_by!(fund_id: @fund.id, name: "Bank") do |a|
    a.entity_id = @fund.entity_id
    a.account_type = "asset"
    a.behaviour = "balance"
  end

  table.hashes.each do |row|
    account = FinancialStatementAccount.find_by!(fund_id: @fund.id, name: row["account"])
    cents = BigDecimal(row["amount"]) # amount_cents, like "these account entries were uploaded:"
    journal = FundLedgerJournal.new(entity_id: @fund.entity_id, fund_id: @fund.id, kind: row["kind"].presence || "payment",
                                    journal_date: Date.parse(row["date"]), description: row["description"], status: "draft")
    [account, bank].each do |a|
      journal.lines.build(entity_id: @fund.entity_id, fund_id: @fund.id, financial_statement_account_id: a.id, amount_cents: cents)
    end
    journal.save!(validate: false)
    journal.update_columns(status: row["status"], approved_at: row["status"] == "approved" ? 1.day.ago : nil)
  end
end

Given('a {string} formula {string} on the fund not yet saved') do |rule_type, name|
  @ledger_formula = FundFormula.new(fund: @fund, entity_id: @fund.entity_id, name:, rule_type:, entry_type: "Allocated #{name}",
                                    formula: "fund_account_entry.amount_cents", rule_for: "accounting", enabled: true)
end

Then('that formula should be valid') do
  expect(@ledger_formula.valid?).to be(true), @ledger_formula.errors.full_messages.inspect
end

Then('that formula should be invalid with {string}') do |message|
  expect(@ledger_formula.valid?).to be(false)
  expect(@ledger_formula.errors.full_messages.join(" ")).to include(message)
end

Then('folio {string} should have no generated account entry {string}') do |folio_id, name|
  expect(AccountEntry.where(fund_id: @fund.id, folio_id:, name:, generated: true, cumulative: false).count).to eq(0)
end

# "amounts" is a comma separated list, compared as a sorted set (one entry per journal, order is not promised)
Then('folio {string} should have generated account entries {string} of amount cents {string}') do |folio_id, name, amounts|
  actual = AccountEntry.where(fund_id: @fund.id, folio_id:, name:, generated: true, cumulative: false).pluck(:amount_cents).map(&:to_d).sort
  expected = amounts.split(",").map { |a| BigDecimal(a.strip) }.sort
  expect(actual).to eq(expected)
end

Then('the generated entries {string} should be named after the journals {string}') do |name, descriptions|
  actual = AccountEntry.where(fund_id: @fund.id, name:, generated: true, cumulative: false).distinct.pluck(:parent_name).sort
  expect(actual).to eq(descriptions.split(",").map(&:strip).sort)
end

# Moves the journal's approval to after the (already created) allocation run started
Given('the GL journal {string} was approved after the run started') do |description|
  journal = FundLedgerJournal.find_by!(fund_id: @fund.id, description:)
  journal.update_columns(approved_at: 1.hour.from_now)
end

Given('the fund has a mapping rule sending {string} {string} to {string}') do |entry_type, name, account_name|
  account = FinancialStatementAccount.find_by!(fund_id: @fund.id, name: account_name)
  FinancialStatementMappingRule.create!(fund: @fund, entity_id: @fund.entity_id, entry_type:, name:, account:)
end
