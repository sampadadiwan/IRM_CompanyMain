# frozen_string_literal: true

# Steps for features/ai/mcp_server/fund_ledger_lookup.feature. Journals and statement figures are saved as the app leaves them, without running
# a generation: the lookup only reads what is stored.

def ledger_account(fund, name) = FinancialStatementAccount.find_by!(fund_id: fund.id, name:)

# "Bank:960000:1000000" => { account => [at the end, at the start] } in cents
def ledger_figures(fund, spec)
  spec.split(", ").to_h do |part|
    name, now, before = part.split(":")
    [ledger_account(fund, name), [now.to_i * 100, before.to_i * 100]]
  end
end

Given("the ledger lookup's {string} keeps a ledger from {string}") do |fund_name, day|
  @entity.permissions.set(:enable_fund_ledger)
  @entity.permissions.set(:enable_account_entries)
  @entity.permissions.set(:enable_funds)
  @entity.save!(validate: false)
  fund = cfo_fund(fund_name).reload
  FundLedgerChartBuilder.apply_template(fund:, key: "indian_aif")
  fund.reload.financial_statement_setting.update!(fiscal_year_start_month: 4)
  FundLedgerSetting.find_or_initialize_by(fund_id: fund.id).update!(entity_id: fund.entity_id, enabled: true, go_live_date: day)
end

Given("the ledger lookup's {string} has the {string} journal {string} on {string} of {string}") do |fund_name, status, description, day, lines|
  fund = cfo_fund(fund_name)
  journal = FundLedgerJournal.new(entity: @entity, fund:, kind: description == "Opening balance" ? "opening" : "payment", journal_date: day, description:, status:)
  lines.split(", ").each do |line|
    name, rupees = line.split(":")
    journal.lines.build(entity: @entity, fund:, account: ledger_account(fund, name), amount_cents: rupees.to_i * 100)
  end
  journal.save!(validate: false)
end

Given("the ledger lookup's journal {string} was sent back because {string}") do |description, reason|
  FundLedgerJournal.find_by!(entity_id: @entity.id, description:).update_columns(rejection_reason: reason)
end

Given("the ledger lookup's {string} has statements to {string} that are locked with {string}") do |fund_name, day, spec|
  fund = cfo_fund(fund_name)
  figures = ledger_figures(fund, spec).to_h do |account, (now, before)|
    [account.id.to_s, { "period" => now - before, "ytd" => now - before, "balance" => now, "opening" => before, "ytd_opening" => before }.transform_values(&:to_s)]
  end
  FinancialStatement.create!(entity: @entity, fund:, start_date: Date.parse(day).beginning_of_quarter, end_date: day, status: "locked", unmapped_count: 0, checks: [],
                             locked_by: @user, locked_at: Time.current, frozen_data: { "figures" => figures })
end

Given("the ledger lookup's {string} has statements to {string} that are a draft with {string}") do |fund_name, day, spec|
  fund = cfo_fund(fund_name)
  first = Date.parse(day).beginning_of_quarter
  stamp = { created_at: Time.current, updated_at: Time.current }
  AllocationRun.insert!({ entity_id: fund.entity_id, fund_id: fund.id, user_id: @user.id, start_date: first, end_date: day, status: "Success", locked: false, **stamp })
  run_id = AllocationRun.where(fund_id: fund.id).maximum(:id)
  ledger_figures(fund, spec).each do |account, (now, before)|
    # The two figures a generation stores for an account that keeps a balance, and the three of one that starts again each period
    stored = account.behaviour == "balance" ? { "" => now, "Opening " => before } : { "" => now - before, "YTD " => now - before, "Since Inception " => now }
    stored.each do |prefix, cents|
      AccountEntry.insert!({ id: AccountEntry.maximum(:id).to_i + 1, entity_id: fund.entity_id, fund_id: fund.id, allocation_run_id: run_id, reporting_date: day, amount_cents: cents,
                             name: "#{FinancialStatementCalculator::FS_NAME_PREFIX}#{prefix}#{account.name}", entry_type: FinancialStatementCalculator::FS_ENTRY_TYPE, cumulative: false, generated: true, **stamp })
    end
  end
  FinancialStatement.create!(entity: @entity, fund:, start_date: first, end_date: day, status: "draft", unmapped_count: 0, checks: [], statements_allocation_run_id: run_id, refreshed_at: Time.current)
end

Given("the ledger lookup's {string} has an entry {string} of {int} on {string} that is on no line") do |fund_name, name, rupees, day|
  fund = cfo_fund(fund_name)
  AccountEntry.insert!({ id: AccountEntry.maximum(:id).to_i + 1, entity_id: fund.entity_id, fund_id: fund.id, name:, entry_type: "Non Deal Expense", reporting_date: day,
                         amount_cents: rupees * 100, cumulative: false, generated: false, created_at: Time.current, updated_at: Time.current })
  FinancialStatement.find_by!(fund_id: fund.id, status: "draft").update_columns(unmapped_count: 1)
end

Given("the ledger lookup's {string} has a bank statement difference of {string} cents to {string}") do |fund_name, cents, day|
  check = { "key" => "cash", "status" => "warning", "diff" => cents, "bank" => "96000000", "statement" => (96_000_000 - cents.to_d).to_s, "note" => "Bank against the bank statement" }
  FinancialStatement.find_by!(fund_id: cfo_fund(fund_name).id, end_date: day).update_columns(checks: [check])
end

# Due 20 days ago, with nothing paid. Written as investor_positions_steps writes a call, which would send notices if it were made
Given(/^the ledger lookup has "([^"]*)" of "([^"]*)" called for (\d+) on "([^"]*)", (approved|not approved)$/) do |investor_name, fund_name, rupees, call_name, state|
  call_id = positions_call(cfo_fund(fund_name), call_name, approved: state == "approved", due: Time.zone.today - 20)
  positions_remittance(positions_folio(fund_name, investor_name), call_id, called: rupees.to_i, paid: 0)
end

Given("the ledger lookup's {string} has {int} more approved journals on {string}") do |fund_name, count, day|
  fund = cfo_fund(fund_name)
  own = { entity_id: fund.entity_id, fund_id: fund.id, kind: "payment", status: "approved", journal_date: day, created_at: Time.current, updated_at: Time.current }
  FundLedgerJournal.insert_all!(Array.new(count) { |n| { **own, description: "Payment #{n + 1}" } })
end

When("I ask for the statement checks of {string} to {string}") do |fund_name, day|
  id = FinancialStatement.find_by!(fund_id: cfo_fund(fund_name).id, end_date: day).id
  step %(I call the get_statement_checks MCP tool with arguments '{"financial_statement_id": #{id}}')
end

When("I ask the ledger lookup about the other firm's fund") do
  step %(I call the fund_ledger MCP tool with arguments '{"view": "status", "fund_id": #{@other_fund.id}}')
end

Then("the ledger lookup's line {string} should read:") do |line, table|
  expected = table.hashes.first
  row = @mcp_payload["rows"].find { |one| one["line"] == line }
  expect(row&.slice(*expected.keys)).to eq(expected)
end

Then("the ledger lookup should not be offered to an investor or a relationship manager") do
  @user.add_role(:rm)
  expect(FundLedgerTool.accessible_by?(User.find(@user.id))).to be(false)
  @user.remove_role(:rm)
  @user.curr_role = "investor"
  expect(FundLedgerTool.accessible_by?(@user)).to be(false)
end
