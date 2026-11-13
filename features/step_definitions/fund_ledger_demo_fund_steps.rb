# Step definitions for features/funds/fund_ledger/demo_fund.feature — the fund_ledger:demo_fund rake task's builder
# (lib/tasks/support/fund_ledger_demo_fund.rb). Users come from the shared ledger setup: Meera makes, Ravi approves.
require Rails.root.join("lib/tasks/support/fund_ledger_demo_fund").to_s

module FundLedgerDemoFundWorld
  def demo_builder(currency, with_issues: false)
    FundLedgerDemoFund.new(entity: @fund.entity, maker: @meera, approver: @ravi, currency:, with_issues:, out: nil)
  end

  # The demo fund's statement sets, oldest first
  def demo_statements
    FinancialStatement.where(fund_id: @demo_fund.id).order(:end_date).to_a
  end
end
World(FundLedgerDemoFundWorld)

When('the demo fund task plans an INR fund') do
  @funds_before = Fund.count
  @demo_plan = demo_builder("INR").plan
end

When('the demo fund task builds an {word} fund') do |currency|
  builder = demo_builder(currency)
  @demo_log = builder.run
  @demo_fund = builder.fund
  @demo_quarters = builder.quarters
end

When('the demo fund task builds a {word} fund') do |currency|
  step "the demo fund task builds an #{currency} fund"
end

When('the demo fund task builds an INR fund with issues') do
  builder = demo_builder("INR", with_issues: true)
  @demo_log = builder.run
  @demo_fund = builder.fund
  @demo_quarters = builder.quarters
end

Then('the demo fund plan mentions {string}') do |text|
  expect(@demo_plan.join(" | ")).to include(text)
end

Then('no demo fund was created') do
  expect(Fund.count).to eq(@funds_before)
end

Then('the demo fund has the ledger on and every quarter but the last locked') do
  expect(FundLedgerSetting.find_by!(fund_id: @demo_fund.id).enabled).to be(true), @demo_log.inspect
  statements = demo_statements
  # One set per finished quarter since go-live
  expect(statements.map(&:end_date)).to eq(@demo_quarters.map(&:last))
  expect(statements.map(&:status)).to eq((["locked"] * (statements.size - 1)) + ["draft"])
end

Then('the last demo quarter is ready with every check passed') do
  last = demo_statements.last
  expect(last.state).to eq("ready")
  expect([last.failed_checks, last.warning_checks, last.unmapped_count]).to eq([[], [], 0]), last.checks_list.inspect
  # Every check ran and passed — none skipped: the balance, the NAV and partners' capital tie-outs, the roll-forward, cash
  # against the bank statement, and (from the second quarter) openings against the previous locked set
  statuses = last.checks_list.to_h { |c| [c["key"], c["status"]] }
  expect(statuses.values_at("balance", "nav", "capital", "roll_forward", "cash")).to eq(["passed"] * 5), last.checks_list.inspect
  expect(statuses["continuity"]).to eq("passed") if demo_statements.size > 1
end

Then('the last demo quarter shows a cash warning and {int} unmapped entry') do |count|
  last = demo_statements.last
  expect(last.state).to eq("ready")
  expect(last.cash_warning?).to be(true), last.checks_list.inspect
  expect(last.unmapped_count).to eq(count)
end

Then('the demo fund\'s journals are {string} only') do |status|
  expect(FundLedgerJournal.where(fund_id: @demo_fund.id).distinct.pluck(:status)).to eq([status])
end

Then('the demo fund has {int} journal waiting for approval and {int} drafts') do |submitted, drafts|
  tally = FundLedgerJournal.where(fund_id: @demo_fund.id).group(:status).count
  expect(tally.values_at("submitted", "draft")).to eq([submitted, drafts])
end
