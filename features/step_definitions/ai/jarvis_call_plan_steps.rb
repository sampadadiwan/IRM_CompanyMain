# frozen_string_literal: true

# Steps for jarvis_call_plans, jarvis_record_plans, jarvis_deal_plans and jarvis_loan_plans.feature. The outbox world builds Demo Capital, its funds, investors and contacts; the plan steps
# (jarvis_plan_steps.rb) the card and the passkey.
module JarvisCallPlanWorld
  CRORE = 10_000_000
  # Columns of the plan table whose cell names a record: the value's name and how it is found
  RECORDS = {
    "fund" => ["fund_id", ->(name) { Fund.find_by!(name:).id }],
    "call" => ["capital_call_id", ->(name) { CapitalCall.find_by!(name:).id }],
    "distribution" => ["capital_distribution_id", ->(title) { CapitalDistribution.find_by!(title:).id }],
    "investor" => ["investor_id", ->(investor_name) { Investor.find_by!(investor_name:).id }],
    "company" => ["portfolio_company_id", ->(investor_name) { Investor.find_by!(investor_name:).id }],
    "in deal" => ["deal_id", ->(name) { Deal.find_by!(name:).id }],
    "deal investor" => ["deal_investor_id", ->(investor_name) { DealInvestor.joins(:investor).find_by!(investors: { investor_name: }).id }],
    "loan" => ["loan_id", ->(borrower_name) { Loan.find_by!(borrower_name:).id }],
    "on" => ["record_id", ->(name) { CapitalCall.find_by!(name:).id }]
  }.freeze

  def jcp_call(name) = CapitalCall.find_by!(name:)

  def jcp_commit(investor_name, fund, crore)
    investor = outbox_investor(investor_name)
    outbox_grant_investor(investor, fund)
    kyc = outbox_kyc(investor_name, verified: true)
    # As the form saves one, so that its amount and everyone's percentage are worked out
    commitment = CapitalCommitment.new(fund:, entity_id: fund.entity_id, investor:, investor_kyc: kyc, folio_id: "JP-#{investor_name.parameterize}", unit_type: "Series A",
                                       folio_currency: fund.currency, fund_close: "First Close", commitment_date: Date.new(2026, 1, 1),
                                       orig_folio_committed_amount_cents: crore * CRORE * 100)
    raise commitment.errors.full_messages.to_sentence unless CapitalCommitmentCreate.call(capital_commitment: commitment).success?
  end

  def jcp_template(fund, file)
    Document.create!(name: "Call Notice", owner_tag: "Call Template", owner: fund, entity_id: fund.entity_id, user: @outbox_meera, template: true,
                     file: File.open(file, "rb"), skip_template_check: true)
  end

  def jcp_notices(call) = Document.not_templates.where(owner_type: "CapitalRemittance", owner_id: call.capital_remittances.select(:id), owner_tag: "Generated")

  def jcp_values(row)
    row.except("action").compact_blank.each_with_object({}) do |(column, cell), values|
      name, find = RECORDS[column]
      # A task or note "on" step 1 is about the call that step makes
      values["record_type"] = "CapitalCall" if column == "on"
      name ||= column == "due" ? "due_date" : column
      name = "distribution_date" if name == "date"
      values[name] = find && !cell.start_with?("step") ? find.call(cell).to_s : cell
    end
  end

  # Something happens in the moment around the save of a call
  def jcp_around_create
    allow(CapitalCallCreate).to receive(:call).and_wrap_original do |original, **args|
      yield(:before)
      original.call(**args).tap { yield(:after) }
    end
  end

  # The investors any email went to: outbox_contacts gives their people addresses that start with the investor's name
  def jcp_emailed_investors
    addressed = ActionMailer::Base.deliveries.flat_map { |mail| [*mail.to, *mail.cc, *mail.bcc] }.uniq
    outbox_firm.investors.pluck(:investor_name).select { |investor| addressed.any? { |address| address.start_with?("#{investor.parameterize}-") } }
  end
end
World(JarvisCallPlanWorld)

Given("{string} has these commitments:") do |fund_name, table|
  fund = outbox_fund("Demo Capital", fund_name)
  table.hashes.each { |row| jcp_commit(row["investor"], fund, row["crore"].to_i) }
end

When("{string} gets a commitment of {int} crore from {string}") { |fund_name, crore, investor| jcp_commit(investor, Fund.find_by!(name: fund_name), crore) }

Given("a commitment of {int} crore from {string} reaches {string} just before the call is saved") do |crore, investor, fund_name|
  jcp_around_create { |moment| jcp_commit(investor, Fund.find_by!(name: fund_name), crore) if moment == :before }
end

Given("{string} has a call notice template") do |fund_name|
  jcp_template(Fund.find_by!(name: fund_name), "public/sample_uploads/Drawdown notice format.docx")
end

Given("{string} has a broken call notice template") { |fund_name| jcp_template(Fund.find_by!(name: fund_name), tc_file("not_a_word_file")) }

# As if raised on the form: the job makes the amounts and the notices
Given("{string} has the call {string} with its notices made") do |fund_name, name|
  fund = Fund.find_by!(name: fund_name)
  call = CapitalCall.new(fund:, entity_id: fund.entity_id, name:, call_basis: "Percentage of Commitment", percentage_called: 10, close_percentages: { "First Close" => 10 },
                         fund_closes: ["First Close"], call_date: Date.new(2027, 2, 1), due_date: Date.new(2027, 3, 15), send_call_notice_flag: true)
  expect(CapitalCallCreate.call(capital_call: call).success?).to be(true)
  CapitalRemittanceDocJob.perform_now(call.id, nil, @outbox_meera.id) if fund.documents.templates.exists?(owner_tag: "Call Template")
end

When("the notices of {string} are approved") { |name| jcp_notices(jcp_call(name)).find_each { |notice| notice.update!(approved: true, approved_by_id: @outbox_meera.id) } }

Given("{string} is approved and {string} was emailed") do |name, investor|
  call = jcp_call(name)
  call.update_columns(approved: true)
  call.capital_remittances.joins(:investor).where(investors: { investor_name: investor }).update_all(notification_sent: true)
end

Given("only the first notice of a call gets made") do
  allow(CapitalRemittanceDocJob).to receive(:perform_later) do |call_id, _remittance_id, user_id|
    first = CapitalRemittance.where(capital_call_id: call_id).order(:id).first
    CapitalRemittanceDocJob.perform_now(call_id, first.id, user_id)
    @jcp_first_notice = Document.not_templates.find_by!(owner: first, owner_tag: "Generated")
  end
end

Given("notices can be made again") do
  # As it is left after the first run, whose own finishing touches come a moment after it is made
  @jcp_first_notice.reload
  allow(CapitalRemittanceDocJob).to receive(:perform_later).and_call_original
end

Then("the first notice was made once") do
  expect(Document.find(@jcp_first_notice.id).updated_at).to eq(@jcp_first_notice.updated_at)
end

Given("Demo Capital requires a second approver") { outbox_firm.entity_setting.update!(approval_maker_checker: true) }

Given("Demo Capital starts requiring a second approver just after the call is saved") do
  jcp_around_create { |moment| EntitySetting.find_by!(entity_id: outbox_firm.id).update!(approval_maker_checker: true) if moment == :after }
end

Given("Arjun is an approver too") { outbox_user_named("Arjun").add_role(:approver) }

# Dates, percentages and names as Jarvis would send them; records by name here, by id in the tool call
When("Meera asks Jarvis to prepare:") do |table|
  ActionMailer::Base.deliveries.clear
  jo_tool("suggest_plan", { "steps" => table.hashes.map { |row| { "action" => row["action"], "values" => jcp_values(row) } } })
end

Then("there is no capital call {string}") { |name| expect(CapitalCall.where(name:)).to be_empty }

Then("{string} is for {int} from {int} folios, unapproved, with {int} notice(s)") do |name, rupees, folios, notices|
  call = jcp_call(name)
  eventually { expect([call.capital_remittances.sum(:call_amount_cents).to_i, call.capital_remittances.count, jcp_notices(call).count]).to eq([rupees * 100, folios, notices]) }
  expect(call.reload.approved).to be(false)
end

Then("{string} is approved by {string}") do |name, who|
  eventually { expect([jcp_call(name).approved, jcp_call(name).approved_by_user&.full_name]).to eq([true, who]) }
end

Then("{string} is due {string}") { |name, date| eventually { expect(jcp_call(name).due_date.iso8601).to eq(date) } }

Then("nobody was emailed about {string}") do |name|
  expect(jcp_emailed_investors).to be_empty
  expect(jcp_call(name).capital_remittances.where(notification_sent: true)).to be_empty
end

Then("the notices of {string} were emailed to {string}") do |name, investors|
  expect(jcp_call(name).capital_remittances.where(notification_sent: [false, nil])).to be_empty
  expect(jcp_emailed_investors.sort).to eq(investors.split(", ").sort)
end

Then("Arjun was asked to approve {string}") do |name|
  notes = Noticed::Notification.where(recipient: outbox_user_named("Arjun")).includes(:event).map { |note| note.event.params.values.join(" ") }
  expect(notes.join(" ")).to include(name).and include("needs your approval")
end

Then("{string} pays {int} investors") { |title, count| eventually { expect(CapitalDistribution.find_by!(title:).capital_distribution_payments.count).to eq(count) } }

Then("every payment of {string} is completed") do |title|
  eventually { expect(CapitalDistribution.find_by!(title:).capital_distribution_payments.pluck(:completed).uniq).to eq([true]) }
end

# ── Investors and portfolio (jarvis_record_plans.feature) ──

Given("{string} holds {int} units of {string}, bought for {int}") do |fund_name, units, company_name, rupees|
  fund = outbox_fund("Demo Capital", fund_name)
  firm = fund.entity
  firm.permissions.set(:enable_fund_portfolios)
  firm.permissions.set(:enable_investors)
  firm.save!(validate: false)
  person = User.find(@outbox_meera.id)
  person.permissions.set(:enable_investors)
  person.save!(validate: false)
  company = FactoryBot.create(:investor, entity: firm, investor_name: company_name, category: "Portfolio Company",
                                         investor_entity: FactoryBot.create(:entity, entity_type: "Company", name: "#{company_name} Pvt"))
  instrument = FactoryBot.create(:investment_instrument, name: "Equity", entity: firm, portfolio_company: company, currency: "INR")
  buy = PortfolioInvestment.new(fund:, entity_id: firm.id, portfolio_company: company, portfolio_company_name: company_name, investment_instrument: instrument,
                                investment_date: Date.new(2026, 1, 10), quantity: units, ex_expenses_base_amount_cents: rupees * 100)
  result = PortfolioInvestmentCreate.call(portfolio_investment: buy)
  raise "#{result[:errors]} #{buy.errors.full_messages}" unless result.success?
end

Given("{string} numbers its own folios") { |fund_name| Fund.find_by!(name: fund_name).update_columns(auto_folio_id: true) }

Then("there is a stakeholder {string} of {string}") do |name, category|
  eventually { expect(Investor.where(entity_id: outbox_firm.id, investor_name: name).pluck(:category)).to eq([category]) }
end

Then("the stakeholder {string} is in {string}") do |name, city|
  eventually { expect(Investor.where(entity_id: outbox_firm.id, investor_name: name).pluck(:city)).to eq([city]) }
end

When("a colleague makes {string} due {string}") { |name, date| jcp_call(name).update!(due_date: date) }

Then("there is no stakeholder {string}, nor an account for {string}") do |name, email|
  expect(Investor.where(investor_name: name)).to be_empty
  expect(Entity.where(primary_email: email)).to be_empty
end

Then("{string} has committed {int} to {string}") do |investor_name, rupees, fund_name|
  eventually do
    found = CapitalCommitment.joins(:investor, :fund).where(investors: { investor_name: }, funds: { name: fund_name })
    expect(found.map { |commitment| commitment.committed_amount_cents.to_i }).to eq([rupees * 100])
  end
end

Then("{string} holds {int} units of {string}") do |fund_name, units, company_name|
  eventually do
    held = PortfolioInvestment.joins(:fund, :portfolio_company).where(funds: { name: fund_name }, investors: { investor_name: company_name })
    expect(held.sum(:quantity).to_i).to eq(units)
  end
end

Then("{string} is valued at {int} a unit on {string}") do |company_name, rupees, date|
  prices = Valuation.where(owner: Investor.find_by!(investor_name: company_name), source: "manual", valuation_date: date).pluck(:per_share_value_cents)
  expect(prices.map(&:to_i)).to eq([rupees * 100])
end

Then("{string} received {int} of income from {string}") do |fund_name, rupees, company_name|
  rows = PortfolioCashflow.joins(:fund).where(funds: { name: fund_name }, portfolio_company: Investor.find_by!(investor_name: company_name))
  eventually { expect(rows.sum(:amount_cents).to_i).to eq(rupees * 100) }
end

Then("{string} has the scenario {string}") { |fund_name, name| eventually { expect(FundScenario.joins(:fund).where(funds: { name: fund_name }).pluck(:name)).to eq([name]) } }

When("Meera asks Jarvis to send those reminders and give Meera the task {string}") do |text|
  @jcp_batch = AgentOutboxMessage.order(:id).last.batch_ref
  jo_tool("suggest_plan", { "steps" => [{ "action" => "send_reminders", "values" => { "batch_ref" => @jcp_batch } }, { "action" => "create_task", "values" => { "details" => text } }] })
end

Then("{int} reminders of the batch are approved or sent") do |count|
  eventually { expect(AgentOutboxMessage.for_batch(@jcp_batch).where(status: %w[approved sending sent]).count).to eq(count) }
end
