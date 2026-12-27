# frozen_string_literal: true

# The loan lookups over /mcp and in the Support Assistant (features/api/mcp_loan_tools.feature,
# features/ai/support_assistant/loan_lookups.feature). Loans come from the loan step files (funds/loan_*_steps.rb), the MCP
# client from mcp_domain_tools_steps.rb. Every call goes over HTTP with a bearer token, as an AI client's does.
# Worked examples: openspec/changes/debt-fund-management/phase7-assistant.md § 5
module McpLoanToolsSteps
  # The names used in a step's table => the input the lookup takes, found by name
  MLN_IDS = {
    "fund" => ["fund_id", ->(name) { Fund.find_by!(name:).id }],
    "loan" => ["loan_id", ->(name) { Loan.find_by!(borrower_name: name).id }],
    "purchase" => ["portfolio_investment_id", ->(name) { PortfolioInvestment.where(portfolio_company_name: name).order(:id).first.id }],
    "sale" => ["portfolio_investment_id", ->(name) { PortfolioInvestment.where(portfolio_company_name: name).where("quantity < 0").order(:id).last.id }]
  }.freeze

  def mln_tools = %w[list_loans get_loan list_loan_payments explain_loan_payment list_loan_receipts get_loan_income list_loan_attention get_loan_period_close get_fund_borrowing why_no_loan_action]

  def mln_arguments(table)
    table.rows_hash.to_h do |key, value|
      input, find = MLN_IDS[key]
      next [input, find.call(value)] if input

      [key, value.match?(/\A\d+\z/) ? value.to_i : value]
    end
  end

  def mln_ask(tool, arguments)
    mcp_call_tool(tool, arguments)
    @mln_answer = JSON.parse(@mcp_tool_text)
  end

  # "loans.0.overdue" in the answer. Money reads "INR 2400000.00", a list its size
  def mln_value(path)
    value = path.split(".").reduce(@mln_answer) { |found, key| found && (found.is_a?(Array) ? found[key.to_i] : found[key]) }
    mln_text(value)
  end

  def mln_text(value)
    case value
    when Hash then value.key?("amount") ? format("%s %.2f", value["currency"], value["amount"]) : value.to_json
    when Array then value.map { |one| mln_text(one) }.join("; ")
    else value.to_s
    end
  end

  # MCP on for a firm, for every role these people have, so that only the loan rules can refuse
  def mln_open_mcp(entity)
    entity.permissions.set(:enable_mcp)
    entity.save!(validate: false)
    setting = entity.entity_setting || entity.build_entity_setting
    setting.update!(mcp_enabled: true, mcp_allowed_roles_list: %w[employee company_admin approver investor investor_advisor])
  end

  # The queries of one call, by someone loaded afresh, as a request does
  def mln_queries(tool, arguments)
    user = User.find(cov_mcp_user.id)
    context = { user:, entity: user.entity }
    [McpToolRegistry.find(tool), arguments.transform_keys(&:to_sym)].then { |lookup, args| cov_count_queries { lookup.call(server_context: context, **args) } }
  end

  # Loans in a fund the user can see. The first due of each is paid, so receipts grow with the loans
  def mln_grow_loans(count)
    lw_clone_loan(ln_loan_of("Kaveri Logistics"), count)
    # lw_clone_loan finds its copies by name, so these must not be found by the next call
    InvestmentInstrument.where(name: (1..count).map { |n| "Loan #{n}" }).find_each { |one| one.update_columns(name: "Copy #{one.id}") }
    Loan.where(fund_id: @fund.id).find_each { |loan| ln_pay_dues(loan, 1) if loan.loan_receipts.none? }
  end
end
World(McpLoanToolsSteps)

# ---------- Who asks ----------

Given('Alpha Capital can be asked over MCP, by {word}') do |name|
  @entity = @fund.entity
  mln_open_mcp(@entity)
  cov_use_mcp_as(ln_user(name))
end

Given('Dev, who can see the fund but not edit it, uses the MCP client') do
  dev = ln_make_user("Dev", "Shah", @fund.entity, roles: %i[employee])
  access = AccessRight.new(entity_id: @fund.entity_id, owner: @fund, user_id: dev.id)
  access.permissions.set(:read)
  access.save!
  cov_use_mcp_as(dev)
end

# X-MB: his firm has loans of its own, so the lookups are his to use
Given('Vikram, of another firm that lends too, uses the MCP client') do
  zenith = FactoryBot.create(:entity, name: "Zenith Ventures", entity_type: "Investment Fund", currency: "INR")
  zenith.permissions.set(:enable_debt_funds)
  mln_open_mcp(zenith)
  cov_use_mcp_as(ln_make_user("Vikram", "Nair", zenith, roles: %i[company_admin]))
end

# X-MA: the worst case, as her own firm has debt funds switched on
Given('Leela, an investor in the fund whose own firm has debt funds, uses the MCP client') do
  office = FactoryBot.create(:entity, name: "Leela Family Office", entity_type: "Investor")
  office.permissions.set(:enable_debt_funds)
  mln_open_mcp(office)
  leela = ln_make_user("Leela", "Menon", office, roles: %i[investor])
  leela.update_column(:curr_role, "investor")
  investor = Investor.create!(investor_entity_id: office.id, investor_name: office.name, entity_id: @fund.entity_id, category: "LP", primary_email: office.primary_email)
  InvestorAccess.create!(investor:, entity_id: @fund.entity_id, user: leela, email: leela.email, first_name: "Leela", last_name: "Menon", approved: true, granter: @meera)
  AccessRight.create!(entity_id: @fund.entity_id, owner: @fund, access_to_investor_id: investor.id)
  cov_use_mcp_as(leela)
end

# An advisor of another firm, switched into Alpha Capital
Given('Asha, an advisor working inside Alpha Capital, uses the MCP client') do
  home = FactoryBot.create(:entity, name: "Asha Advisory", entity_type: "Investment Fund")
  asha = ln_make_user("Asha", "Pillai", @fund.entity, roles: %i[employee investor_advisor])
  asha.update_columns(advisor_entity_id: home.id, advisor_entity_roles: "employee,investor_advisor", curr_role: "employee")
  cov_use_mcp_as(asha)
end

Given("Alpha Capital's debt funds switch is off") do
  @fund.entity.permissions.unset(:enable_debt_funds)
  @fund.entity.save!(validate: false)
end

Given('the user {word} has no access to Funds') do |name|
  user = ln_user(name)
  user.permissions.unset(:enable_funds)
  user.save!(validate: false)
end

Given("Alpha Growth Fund's loans are switched on") do
  @growth.features.set(:enable_loans)
  @growth.save!
end

Given('a feeder fund {string} of Alpha Credit Fund I') do |name|
  FactoryBot.create(:fund, entity: @fund.entity, name:, currency: "INR", unit_types: "A1", master_fund: @fund)
end

# ---------- Records ----------

Given('{int} rupees came in from Kaveri on {string}, as an early repayment') do |amount, date|
  ln_ok(ln_request do
    LoanReceiptPoster.call(ln_loan_of("Kaveri Logistics"), { received_on: Date.parse(date), cash_cents: amount * 100, tax_cents: 0, excess_use: "early", due_ids: [], client_token: SecureRandom.uuid }, user: @meera)
  end)
end

Given('{int} rupees came in from {string} on {string}, with the reference {string}') do |amount, borrower, date, reference|
  ln_ok(ln_request do
    LoanReceiptPoster.call(ln_loan_of(borrower), { received_on: Date.parse(date), cash_cents: amount * 100, tax_cents: 0, reference:, excess_use: "on_account", client_token: SecureRandom.uuid }, user: @meera)
  end)
end

Given('the last receipt was reversed, because {string}') do |reason|
  ln_ok(ln_request { LoanReceiptPoster.reverse(LoanReceipt.live.order(:id).last, user: @meera, reason:) })
end

Given('Meera wrote the note {string} on the Kaveri loan') do |text|
  Note.create!(entity: @fund.entity, user: @meera, owner: ln_loan_of("Kaveri Logistics"), details: text, on: Time.current)
end

Given('the Kaveri loan has a task {string}') do |text|
  Task.create!(entity: @fund.entity, for_entity: @fund.entity, user: @meera, assigned_to: @meera, owner: ln_loan_of("Kaveri Logistics"), details: text, due_date: Time.zone.today)
end

# ---------- Asking ----------

When('the MCP client asks {string} with:') { |tool, table| mln_ask(tool, mln_arguments(table)) }

When('the MCP client asks {string} about the Kaveri loan') do |tool|
  mln_ask(tool, { "record_type" => "Loan", "record_id" => ln_loan_of("Kaveri Logistics").id })
end

When('the MCP client asks for a loan number that does not exist') { mln_ask("get_loan", { "loan_id" => Loan.maximum(:id) + 1_000 }) }

# ---------- Answers ----------

Then('the loan answer has:') do |table|
  table.rows_hash.each { |path, value| expect(mln_value(path)).to eq(value), "#{path}: #{mln_value(path)}\n#{@mln_answer.to_json.first(3000)}" }
end

Then('{string} in the loan answer includes {string}') { |path, text| expect(mln_value(path)).to include(text) }

Then('the loan answer has no {string}') { |path| expect(mln_value(path)).to eq("") }

Then('the loan lookup is refused with {string}') { |message| expect(@mln_answer).to eq("error" => message) }

Then('the loan lookup is refused, naming {string}') { |text| expect(@mln_answer.fetch("error")).to include(text) }

Then('the refusal reads the same as for the loan of {string}') do |borrower|
  missing = @mln_answer.fetch("error")
  asked = @mcp_last_call.last["loan_id"]
  loan = Loan.find_by!(borrower_name: borrower)
  mln_ask("get_loan", { "loan_id" => loan.id })
  # Only the number differs, and it is the one asked for
  expect(@mln_answer.fetch("error").sub(loan.id.to_s, "N")).to eq(missing.sub(asked.to_s, "N"))
  expect(missing).to eq("Loan #{asked} not found or no access")
end

# Each lookup that takes a loan or a fund says the same about another firm's, and names nobody
Then('every loan lookup refuses the Kaveri loan and its fund, naming nobody') do
  loan = ln_loan_of("Kaveri Logistics")
  calls = { "get_loan" => {}, "explain_loan_payment" => { "due_on" => "2027-02-14" }, "list_loan_payments" => {}, "list_loan_receipts" => {}, "get_loan_income" => {},
            "why_no_loan_action" => { "action" => "write_off" } }
  calls.each do |tool, rest|
    mln_ask(tool, { "loan_id" => loan.id, **rest })
    expect(@mln_answer).to eq("error" => "Loan #{loan.id} not found or no access"), "#{tool}: #{@mln_answer}"
  end
  %w[list_loans list_loan_payments list_loan_receipts get_loan_income list_loan_attention get_loan_period_close get_fund_borrowing].each do |tool|
    mln_ask(tool, { "fund_id" => loan.fund_id })
    expect(@mln_answer).to eq("error" => "Fund #{loan.fund_id} not found or no access"), "#{tool}: #{@mln_answer}"
  end
  mln_ask("list_loans", {})
  expect(@mln_answer).to include("total_count" => 0, "loans" => [])
end

Then('no loan lookup is offered, and calling one by name is an unknown tool') do
  expect(cov_listed_tools & mln_tools).to eq([])
  mln_tools.each { |name| step %(calling "#{name}" by name gets the same error as an unknown lookup) }
end

Then('all ten loan lookups are offered') { expect(cov_listed_tools).to include(*mln_tools) }

# H-MD: the same borrowers and words as the screen, in its order
Then("the loan answer lists the Overview's rows, in its order") do
  shown = lw_attention.map { |row| row.values_at("Borrower", "Says") }
  expect(shown.size).to be > 2
  # The screen adds the amount to the same line
  items = @mln_answer["items"].map { |item| [item["borrower"], [item["title"], (FundLedgerFormat.money((item["amount"]["amount"] * 100).round, item["amount"]["currency"]) if item["amount"])].compact.join(" · ")] }
  expect(items).to eq(shown)
end

# H-MG: what the Actions menu says beside the greyed-out action
Then("the reason is the one on the loan's Actions menu") do
  ln_sign_in("Meera")
  visit loan_path(ln_loan_of("Kaveri Logistics"))
  find("#loan_actions").click
  find("#credit_write_off_unavailable").hover
  expect(page).to have_css(".tooltip", text: @mln_answer["reasons"].first)
end

Then('no loan lookup changed anything') do
  counts = -> { [Loan, LoanDraw, LoanDue, LoanReceipt, LoanCreditDecision, LoanPeriodClose, PortfolioInvestment, PortfolioCashflow, Audited::Audit, FundLedgerJournal].map { |model| model.unscoped.count } + [Loan.maximum(:updated_at), LoanDue.maximum(:updated_at)] }
  before = counts.call
  loan = ln_loan_of("Kaveri Logistics").id
  WhyNoLoanActionTool::ACTIONS.each_key { |action| mln_ask("why_no_loan_action", { "action" => action, "loan_id" => loan }) }
  mln_ask("get_loan_period_close", { "fund_id" => @fund.id })
  mln_ask("get_loan_income", { "fund_id" => @fund.id })
  expect(counts.call).to eq(before)
end

# ---------- Speed ----------

Then('these loan lookups take the same number of queries for 2 loans and for 14:') do |table|
  mln_grow_loans(1)
  asked = table.rows.map { |tool, arguments| [tool, JSON.parse(arguments).transform_values { |value| value == "the fund" ? @fund.id : value }] }
  few = asked.map { |tool, arguments| mln_queries(tool, arguments) }
  mln_grow_loans(12)
  asked.zip(few).each do |(tool, arguments), before|
    after = mln_queries(tool, arguments)
    puts "#{tool}: #{before.size} queries for 2 loans, #{after.size} for 14"
    expect(after.size).to be <= before.size, "#{tool}: #{before.size} → #{after.size}\n#{(after - before).join("\n")}"
  end
end

# ---------- Support Assistant ----------

# Golden Angels as a firm that lends: the loan steps then work on its fund, with Meera as the maker
Given('Golden Angels Fund I lends to borrowers') do
  @entity.permissions.set(:enable_debt_funds)
  @entity.permissions.set(:enable_fund_portfolios)
  @entity.update!(currency: "INR")
  @fund.features.set(:enable_loans)
  @fund.save!
  @meera = @user
  @meera.add_role(:approver)
  @rahul = ln_make_user("Rahul", "Rao", @entity, roles: %i[company_admin approver])
end

Given('the model will ask the loan lookup {string} with:') do |tool, table|
  @scripted_llm.calls << [tool, mln_arguments(table)]
end

Then("the model's instructions mention loans") { expect(@scripted_llm.question_chat.instructions.to_s).to include("load_skill with loans") }

Then("the model's instructions and guides say nothing about loans") do
  chat = @scripted_llm.question_chat
  expect(chat.instructions.to_s).not_to match(/load_skill with loans|A loan the fund made/)
  expect(chat.tools.find { |tool| tool.name == "load_skill" }.description).not_to include("loans —")
end

# The LP assistant reads only the tables it lists, by name
Then('the LP assistant can read no loan or borrowing table') do
  loan_tables = ActiveRecord::Base.connection.tables.grep(/\A(loan_|loans\z|fund_borrowing|fund_facilit|benchmark_rates\z)/)
  expect(loan_tables).to include("loans", "loan_dues", "loan_receipts", "fund_borrowings", "fund_facilities")
  expect(LpQueryScope::MODELS.keys & loan_tables).to eq([])
  guides = Rails.root.glob("app/packs/ai/lp_assistant/skills/*.md").map(&:read).join
  expect(loan_tables.select { |table| guides.match?(/\b#{table}\b/) }).to eq([])
end
