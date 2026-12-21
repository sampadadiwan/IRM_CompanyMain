# frozen_string_literal: true

# Steps for add-support-assistant-coverage: the area gate (features/api/mcp_feature_gating.feature), the new
# lookups (features/api/mcp_domain_tools.feature), their isolation (features/security/
# support_assistant_coverage_isolation.feature) and the list-rule fixes (features/security/list_scope_fixes.feature).
# Golden Angels is @entity (Meera, company admin) and Blue Peak is @blue_peak, as in mcp_coverage_tools_steps.rb;
# lookups are called over POST /mcp with a bearer token (McpHttpClient).
# Worked examples: openspec/changes/add-support-assistant-coverage/business-rules.md

module McpDomainToolsSteps
  # Golden Angels' users other than Meera, by first name ("Kiran" → Kiran Rao)
  def cov_users = (@cov_users ||= {})

  def cov_user(first_name)
    cov_users.fetch(first_name) { User.find_by!(first_name:) }
  end

  # Gives `user` a bearer token for the MCP client; the next call is made as them
  def cov_use_mcp_as(user)
    app = Doorkeeper::Application.create!(name: "Cucumber MCP client #{user.first_name}", redirect_uri: "https://localhost/callback",
                                          scopes: "read")
    @mcp_token = Doorkeeper::AccessToken.create!(application: app, resource_owner_id: user.id, entity_id: user.entity_id,
                                                 scopes: "read", expires_in: 1.hour.to_i).plaintext_token
    @mcp_client = nil
    @cov_mcp_user = user
  end

  # @return [Array<String>] the lookup names the MCP server lists for the token's user
  def cov_listed_tools
    @mcp_client ||= McpHttpClient.new(@mcp_token)
    reply = JSON.parse(@mcp_client.rpc("tools/list").body)
    Array(reply.dig("result", "tools")).pluck("name")
  end

  # The firm a step's "Golden Angels" / "Blue Peak" names
  def cov_firm(name)
    { "Golden Angels" => @entity, "Blue Peak" => @blue_peak }.fetch(name)
  end

  # A record named in a step, of an allow-listed record type
  def cov_record(type, name)
    case type
    when "Deal" then Deal.find_by!(name:)
    when "DealingDate" then DealingDate.find_by!(date: Date.iso8601(name))
    when "SideLetterObligation" then SideLetterObligation.find_by!(title: name)
    when "FinancialStatement" then FinancialStatement.joins(:fund).find_by!(funds: { name: name.split(" Q").first })
    when "InvestorAccess" then InvestorAccess.find_by!(email: name)
    when "Task" then Task.find_by!(details: name)
    when "Investor" then Investor.find_by!(investor_name: name)
    when "DealInvestor" then DealInvestor.find_by!(investor_name: name)
    when "CapitalCall" then CapitalCall.find_by!(name:)
    else raise "no record finder for #{type}"
    end
  end

  def cov_flag_off(entity, flag)
    entity.permissions.unset(flag.to_sym)
    entity.save!(validate: false)
  end
end
World(McpDomainToolsSteps)

# ---- Switches and users ----------------------------------------------------------------------------------

Given("Golden Angels has the firm feature {string} off") do |flag|
  cov_flag_off(@entity, flag)
end

Given("Golden Angels has the firm feature {string} on") do |flag|
  @entity.permissions.set(flag.to_sym)
  @entity.save!(validate: false)
end

Given("Golden Angels has the side-letter agent on") do
  @entity.support_agents.set(:side_letter_obligation_agent)
  @entity.save!(validate: false)
end

# An employee of Golden Angels whose module access leaves out the named modules (comma-separated flags)
Given("{string} is a Golden Angels employee without {string}") do |full_name, flags|
  first_name, last_name = full_name.split(" ", 2)
  user = FactoryBot.create(:user, entity: @entity, first_name:, last_name:)
  user.add_role(:employee)
  user.update!(curr_role: "employee")
  flags.split(", ").each { |flag| user.permissions.unset(flag.to_sym) }
  user.save!(validate: false)
  cov_users[first_name] = user
end

Given("{string} uses the MCP client") do |first_name|
  cov_use_mcp_as(cov_user(first_name))
end

Given("Meera uses the MCP client again") do
  cov_use_mcp_as(@user)
end

Then("the MCP lookups include {string}") do |names|
  listed = cov_listed_tools
  names.split(", ").each { |name| expect(listed).to include(name) }
end

Then("the MCP lookups do not include {string}") do |names|
  listed = cov_listed_tools
  names.split(", ").each { |name| expect(listed).not_to include(name) }
end

# ---- Records ---------------------------------------------------------------------------------------------

Given("{string} has the deal {string} with a target of {string}") do |firm, name, amount|
  entity = cov_firm(firm)
  FactoryBot.create(:deal, entity:, name:, amount_cents: amount.delete(",").to_i * 100, currency: "INR", units: "Crores")
end

Given("Golden Angels changed the deal {string} target to {string}") do |name, amount|
  Deal.find_by!(name:).update!(amount_cents: amount.delete(",").to_i * 100)
end

When("the MCP client calls {string} about the {word} {string}") do |tool, type, name|
  mcp_call_tool(tool, { "record_type" => type, "record_id" => cov_record(type, name).id })
end

# ---- Area gate in the catalogue (H1, X1–X3) --------------------------------------------------------------

Then("every MCP lookup belongs to a known area") do
  known = McpAreas.names
  McpToolRegistry.all.each do |tool| # rubocop:disable Rails/FindEach -- an Array of tool classes, not a relation
    expect(known).to include(tool.area), "#{tool.tool_name} names #{tool.area.inspect}"
  end
end

Then("a catalogue file whose lookup declares no area is refused, naming the lookup") do
  Dir.mktmpdir do |dir|
    File.write(File.join(dir, "probe.yml"), { "entity" => "probe", "label" => "Probe", "model" => "Fund", "description" => "x",
                                              "tools" => { "list_probes" => { "kind" => "list", "summary" => "x" } } }.to_yaml)
    expect { McpOntology.build_entities(dir) }.to raise_error(McpOntology::MissingArea, /list_probes/)
  end
end

Then("a catalogue file naming the area {string} is refused, naming the area") do |area|
  Dir.mktmpdir do |dir|
    File.write(File.join(dir, "probe.yml"), { "entity" => "probe", "label" => "Probe", "model" => "Fund", "description" => "x",
                                              "area" => area,
                                              "tools" => { "list_probes" => { "kind" => "list", "summary" => "x" } } }.to_yaml)
    expect { McpOntology.build_entities(dir) }.to raise_error(McpOntology::UnknownArea, /#{area}.*|list_probes/)
  end
end

Then("an area map naming the user switch {string} is refused, naming the area and the switch") do |flag|
  expect { McpAreas.validate!({ "deals" => { "user_flag" => flag } }) }
    .to raise_error(McpAreas::UnknownFlag, /deals.*#{flag}/)
end

# ---- Support Assistant (X24) -----------------------------------------------------------------------------

Given("Meera's module access leaves out {string}") do |flags|
  flags.split(", ").each { |flag| @user.permissions.unset(flag.to_sym) }
  @user.save!(validate: false)
end

Then("the model's instructions do not mention {string}") do |words|
  instructions = @scripted_llm.question_chat.instructions.to_s
  words.split(", ").each { |word| expect(instructions).not_to include(word) }
end

# ---- Screens: tasks and notes (H21, H22, E21, E22) -------------------------------------------------------

Given("{string} has the task {string} assigned to {string}") do |firm, details, first_name|
  entity = cov_firm(firm)
  task = Task.new(entity:, for_entity: entity, details:, due_date: Date.current + 3.days, user: @user,
                  assigned_to: cov_user(first_name), owner: entity)
  # E21 — an assignee from another firm can no longer be set (M28), but rows saved before that rule stay;
  # those are the ones the "assigned to me" list must not leak, so this one is written as such a row
  entity == @entity ? task.save! : task.save!(validate: false)
end

Given("{string} wrote the note {string} at {string}") do |first_name, details, firm|
  entity = cov_firm(firm)
  Note.create!(entity:, user: cov_user(first_name), details:, on: Time.current)
end

Given("{string} signs in to CapHive") do |first_name|
  Capybara.reset_sessions!
  log_in(first_name == "Meera" ? @user : cov_user(first_name))
end

When("they open the tasks list") do
  visit tasks_path(q: { completed_eq: false })
end

When("they open the notes list") do
  visit notes_path
end

Then("the list shows {string}") do |text|
  expect(page).to have_content(text)
end

Then("the list does not show {string}") do |text|
  expect(page).to have_no_content(text)
end

# ---- Records for the record-type rows (H25, E25–E27) -----------------------------------------------------

module McpDomainToolsSteps
  # Golden Angels Fund I (created on first use)
  def cov_fund_one
    Fund.find_by(entity: @entity, name: "Golden Angels Fund I") ||
      FactoryBot.create(:fund, entity: @entity, name: "Golden Angels Fund I", currency: "INR")
  end

  # Ravi Menon, a Golden Angels investor (created on first use)
  def cov_ravi
    Investor.find_by(entity: @entity, investor_name: "Ravi Menon") ||
      FactoryBot.create(:investor, entity: @entity, investor_name: "Ravi Menon",
                                   investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "Ravi Menon Family"))
  end

  # Ravi's commitment of ₹1,00,00,000 in Golden Angels Fund I (created on first use)
  def cov_ravi_commitment
    CapitalCommitment.find_by(investor: cov_ravi, fund: cov_fund_one) ||
      FactoryBot.create(:capital_commitment, fund: cov_fund_one, entity: @entity, investor: cov_ravi,
                                             folio_committed_amount_cents: 100_000_000_00, folio_id: "GA-7")
  end
end

Given("Golden Angels has the open-ended fund {string} with a dealing day on {string}") do |name, date|
  @fund = FactoryBot.create(:fund, entity: @entity, name:, currency: "INR", unit_types: "A")
  make_fund_evergreen(@fund, @user)
  day = Date.iso8601(date)
  DealingDate.find_or_create_by!(fund: @fund, date: day) do |dealing_date|
    dealing_date.entity = @entity
    dealing_date.cutoff_at = day.beginning_of_day - 5.days
    dealing_date.payment_timing = "before"
  end
end

Given("Ravi Menon's side letter has the obligation {string}") do |title|
  commitment = cov_ravi_commitment
  document = SideLetter.find_by(capital_commitment: commitment)&.document ||
             FactoryBot.create(:document, entity: @entity, owner: commitment, name: "Side Letter", user: @user,
                                          folder: commitment.document_folder || Folder.first)
  # One side letter per commitment: later obligations join the first one
  side_letter = SideLetter.find_by(capital_commitment: commitment) ||
                FactoryBot.create(:side_letter, capital_commitment: commitment, entity: @entity, document:)
  FactoryBot.create(:side_letter_obligation, side_letter:, entity: @entity, title:, owner_team: "legal")
end

Given("Golden Angels Fund I has the financial statement for {string} to {string}") do |from, to|
  FinancialStatement.create!(entity: @entity, fund: cov_fund_one, start_date: Date.iso8601(from), end_date: Date.iso8601(to),
                             status: "draft")
end

Given("Golden Angels gave {string} access as an investor contact") do |email|
  FactoryBot.create(:investor_access, entity: @entity, investor: cov_ravi, email:, first_name: "Ravi", last_name: "Menon",
                                      approved: true, granter: @user)
end

When("they open the fund's dealing days") do
  visit "/funds/#{@fund.id}/evergreen/dealing?filter=all"
end

# X17 — Ravi as a portal user of his own investor firm (the investor persona)
Given("Golden Angels' investor {string} signs in to CapHive") do |name|
  investor = name == "Ravi Menon" ? cov_ravi : Investor.find_by!(investor_name: name)
  first_name, last_name = name.split(" ", 2)
  lp = FactoryBot.create(:user, entity: investor.investor_entity, first_name:, last_name:)
  expect(lp.reload.curr_role).to eq("investor")
  Capybara.reset_sessions!
  log_in(lp)
end

# ---- Phase 2: deals, tasks, notes, email templates -------------------------------------------------------

module McpDomainToolsSteps
  # An investor of `entity` by name (created on first use; Ravi Menon is the shared one)
  def cov_investor_named(entity, name)
    return cov_ravi if name == "Ravi Menon" && entity == @entity

    Investor.find_by(entity:, investor_name: name) ||
      FactoryBot.create(:investor, entity:, investor_name: name,
                                   investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"))
  end

  # One pipeline row on `deal` at the step `step_title`, last contacted `days_ago` days ago, its own steps
  # generated from the deal's plan (as GenerateDealActivitiesJob does)
  def cov_pipeline_row(deal, investor_name, step_title, days_ago, primary_cents: 10_000_000_00)
    step = DealActivity.find_by!(deal:, deal_investor_id: nil, title: step_title)
    row = DealInvestor.new(deal:, entity: deal.entity, investor: cov_investor_named(deal.entity, investor_name), investor_name:,
                           status: "Active", primary_amount_cents: primary_cents, secondary_investment_cents: 0, fee_cents: 0,
                           deal_activity: step)
    row.skip_activity_generation = true
    row.save!
    row.create_activities
    row.update_columns(last_interaction_date: Date.current - days_ago, updated_at: days_ago.days.ago)
    row
  end

  # The user the MCP token belongs to
  def cov_mcp_user = @cov_mcp_user || @user

  # A Golden Angels email template for the capital call notice
  def cov_call_template(owner, subject, enabled: true)
    CustomNotification.create!(entity: owner.entity, owner:, subject:, body: "<div>Dear investor, #{subject}.</div>",
                               email_method: "notify_capital_remittance", for_type: "CapitalCall", enabled:)
  end

  # Counts the SQL a block runs (schema and cached queries left out), as the page budgets do
  # @return [Array<String>] the SQL run, so a failed budget shows what ran
  def cov_count_queries(&)
    sqls = []
    counter = ->(*, payload) { sqls << payload[:sql].truncate(160) unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    sqls
  end
end

# -- People

Given("{string} is a Golden Angels employee") do |full_name|
  first_name, last_name = full_name.split(" ", 2)
  user = FactoryBot.create(:user, entity: @entity, first_name:, last_name:)
  user.add_role(:employee)
  user.update!(curr_role: "employee")
  cov_users[first_name] = user
end

# E5, X18, X19 — a Blue Peak employee who also works for Golden Angels as a Fund Advisor, at home in Blue Peak
# until switched in. The grant's modules (comma-separated flags) are what they get in Golden Angels.
Given("{string} works at Blue Peak and is a Fund Advisor for Golden Angels with {string}") do |full_name, flags|
  first_name, last_name = full_name.split(" ", 2)
  user = FactoryBot.create(:user, entity: @blue_peak, first_name:, last_name:)
  user.add_role(:employee)
  user.add_role(:investor_advisor)
  user.update_columns(advisor_entity_id: @blue_peak.id, advisor_entity_roles: "employee,investor_advisor", curr_role: "employee")
  grant = InvestorAdvisor.new(entity_id: @entity.id, email: user.email, allowed_roles: ["employee"])
  flags.split(", ").each { |flag| grant.permissions.set(flag.to_sym) }
  grant.user = user
  grant.save(validate: false)
  cov_users[first_name] = user
end

Given("{string} switches into Golden Angels") do |first_name|
  user = cov_user(first_name)
  InvestorAdvisor.find_by!(user_id: user.id, entity_id: @entity.id).switch(user)
  cov_users[first_name] = user.reload
end

# E6 — a group company's admin; the group has Deals on
Given("an admin of the group company {string} uses the MCP client") do |name|
  group = FactoryBot.create(:entity, entity_type: "Group Company", name:)
  group.permissions.set(:enable_mcp)
  group.permissions.set(:enable_deals)
  group.save!(validate: false)
  (group.entity_setting || group.build_entity_setting).update!(mcp_enabled: true)
  admin = FactoryBot.create(:user, entity: group, first_name: "Gita", last_name: "Group")
  admin.add_role(:company_admin)
  admin.add_role(:employee)
  cov_use_mcp_as(admin.reload)
end

# X4 — a lookup the gate leaves out answers exactly like a name no lookup has
Then("calling {string} by name gets the same error as an unknown lookup") do |name|
  @mcp_client ||= McpHttpClient.new(@mcp_token)
  hidden = JSON.parse(@mcp_client.rpc("tools/call", params: { name:, arguments: { deal_id: 1 } }).body)["error"]
  unknown = JSON.parse(@mcp_client.rpc("tools/call", params: { name: "list_no_such_lookup", arguments: { deal_id: 1 } }).body)["error"]
  expect(hidden).to be_present, "#{name} answered instead of failing"
  expect(hidden["code"]).to eq(unknown["code"])
  expect(hidden["message"].to_s.sub(name, "NAME")).to eq(unknown["message"].to_s.sub("list_no_such_lookup", "NAME"))
end

# -- Deals and pipelines

Given("the deal {string} has the steps {string}") do |name, titles|
  deal = Deal.find_by!(name:)
  titles.split(", ").each_with_index do |title, index|
    DealActivity.acts_as_list_no_update do
      DealActivity.create!(deal:, entity_id: deal.entity_id, title:, sequence: index + 1, days: 7, status: "Template",
                           notify_employees: title == "Due diligence")
    end
  end
end

Given("the deal {string} treats {int} idle days as stuck") do |name, days|
  Deal.find_by!(name:).update_columns(stagnant_days: days)
end

Given("{string} is at {string} on the deal {string}, last contacted {int} days ago") do |investor_name, step, name, days|
  cov_pipeline_row(Deal.find_by!(name:), investor_name, step, days)
end

Given("{int} more investors are at {string} on the deal {string}, last contacted {int} days ago") do |count, step, name, days|
  deal = Deal.find_by!(name:)
  count.times { |n| cov_pipeline_row(deal, "Investor #{format('%02d', n + 1)}", step, days) }
end

Given("{string} has {int} more deals") do |firm, count|
  entity = cov_firm(firm)
  count.times { |n| FactoryBot.create(:deal, entity:, name: "Deal #{format('%02d', n + 1)}", amount_cents: 10_000_000_00, currency: "INR", units: "Crores") }
end

When("the MCP client calls {string} for the deal {string}") do |tool, name|
  mcp_call_tool(tool, { "deal_id" => Deal.find_by!(name:).id })
end

When("the MCP client calls {string} with the deal {string} and limit {int}") do |tool, name, limit|
  mcp_call_tool(tool, { "deal_id" => Deal.find_by!(name:).id, "limit" => limit })
end

When("the MCP client calls {string} for the deal {string} and {string}") do |tool, name, investor_name|
  deal = Deal.find_by!(name:)
  mcp_call_tool(tool, { "deal_id" => deal.id, "deal_investor_id" => DealInvestor.find_by!(deal:, investor_name:).id })
end

# H23 — the step move as PerformActivityAction#notify_activity_move sends it to the firm's admins
Given("{string} was moved to {string} on the deal {string}") do |investor_name, step, name|
  deal = Deal.find_by!(name:)
  row = DealInvestor.find_by!(deal:, investor_name:)
  row.update!(deal_activity: DealActivity.find_by!(deal:, deal_investor_id: nil, title: step))
  DealActivityMoveNotifier.with(record: row, entity_id: row.entity_id, activity_title: step,
                                email_method: "deal_activity_move").deliver(@user)
end

# -- Tasks and notes

Given("Ravi Menon has the tasks {string}, due in {int} days") do |list, days|
  list.split(", ").each do |details|
    Task.create!(entity: @entity, for_entity: @entity, owner: cov_ravi, details:, due_date: Date.current + days,
                 user: @user, assigned_to: @user)
  end
end

Given("Golden Angels has the general task {string}") do |details|
  Task.create!(entity: @entity, for_entity: @entity, details:, due_date: Date.current + 7, user: @user, assigned_to: @user)
end

Given("Golden Angels has {int} open tasks") do |count|
  now = Time.current
  rows = Array.new(count) do |n|
    { entity_id: @entity.id, for_entity_id: @entity.id, details: "Open task #{n + 1}", completed: false, status: "todo",
      due_date: Date.current + 3, user_id: @user.id, assigned_to_id: @user.id, created_at: now, updated_at: now }
  end
  Task.insert_all!(rows)
end

Given("Meera wrote a note about Ravi Menon {string} with a reminder on {string}") do |text, date|
  note = Note.create!(entity: @entity, user: @user, owner: cov_ravi, details: text, on: Date.current)
  Reminder.create!(entity: @entity, owner: note, due_date: Date.iso8601(date), email: "meera.reminders@example.com", note: "Follow up")
end

Given("Meera wrote a note about Ravi Menon of {int} characters") do |length|
  text = ("Ravi wants the quarterly letter earlier. " * 20)[0, length]
  Note.create!(entity: @entity, user: @user, owner: cov_ravi, details: "<div>#{text}</div>", on: Date.current)
end

Given("Meera wrote {int} more notes about Ravi Menon") do |count|
  count.times { |n| Note.create!(entity: @entity, user: @user, owner: cov_ravi, details: "Call #{n + 1}", on: Date.current - n) }
end

Given("{string} wrote the note {string} at {string} about its investor") do |first_name, details, firm|
  entity = cov_firm(firm)
  investor = Investor.where(entity:).first
  Note.create!(entity:, user: cov_user(first_name), owner: investor, details:, on: Date.current)
end

Then("the tool result lists {int} rows") do |count|
  data = JSON.parse(@mcp_tool_text)
  rows = data.is_a?(Hash) ? data.fetch("rows") : data
  expect(rows.size).to eq(count)
end

# A cut list comes back in two text parts, which the client step joins with a newline: the rows, then the notice with the true count
Then("the tool result has {int} rows and says it was cut from {int}") do |count, total|
  rows, notice = @mcp_tool_text.split("\n", 2).map { |part| JSON.parse(part) }
  expect(rows.size).to eq(count)
  expect(notice).to include("truncated" => true, "returned" => count, "total_count" => total)
end

# E12 — the note's text: plain, cut to the limit with "…"
Then("the note text in the tool result has {int} characters, ending {string}") do |length, ending|
  text = JSON.parse(@mcp_tool_text).first.fetch("text")
  expect(text.length).to eq(length)
  expect(text).to end_with(ending)
  expect(text).not_to include("<div>")
end

# -- Email templates

Given("{string} has the capital call {string}") do |fund_name, call_name|
  fund = Fund.find_by(name: fund_name) || (fund_name == "Golden Angels Fund I" ? cov_fund_one : raise("no fund #{fund_name}"))
  call = CapitalCall.new(fund:, entity: fund.entity, name: call_name, due_date: Date.current + 21, call_date: Date.current + 21,
                         call_basis: "Percentage of Commitment", percentage_called: 10, fund_closes: ["All"])
  call.save!(validate: false)
end

Given("Golden Angels Fund I has the call notice template {string}") do |subject|
  cov_call_template(cov_fund_one, subject)
end

Given("the capital call {string} has its own call notice template {string}") do |call_name, subject|
  cov_call_template(CapitalCall.find_by!(name: call_name), subject)
end

Given("Golden Angels has the firm-wide template {string}") do |subject|
  CustomNotification.create!(entity: @entity, owner: @entity, subject:, body: "KYC please", email_method: "notify_kyc_required",
                             for_type: "InvestorKyc", enabled: true)
end

Given("Golden Angels Fund I has {int} more call notice templates") do |count|
  count.times { |n| cov_call_template(cov_fund_one, "Fund notice #{n + 1}", enabled: false) }
end

Given("every Golden Angels email template is disabled") do
  CustomNotification.where(entity: @entity).update_all(enabled: false)
end

When("the MCP client explains the call notice template of {string}") do |call_name|
  mcp_call_tool("explain_notice_template", { "record_type" => "CapitalCall", "record_id" => CapitalCall.find_by!(name: call_name).id,
                                             "email_method" => "notify_capital_remittance" })
end

# -- Query budgets (design › Performance › Query budget): the last MCP call, repeated in-process as the same user

Then("that lookup runs at most {int} database queries") do |budget|
  name, arguments = @mcp_last_call
  tool = McpToolRegistry.find(name)
  user = cov_mcp_user.reload
  # The request has the user and entity loaded already (McpController); only the lookup's own queries count
  context = { user:, entity: user.entity }
  sqls = cov_count_queries { tool.call(server_context: context, **arguments.transform_keys(&:to_sym)) }
  puts "#{name} queries: #{sqls.size}"
  expect(sqls.size).to be <= budget, "#{name}: #{sqls.size} queries, budget #{budget}:\n#{sqls.join("\n")}"
end

# -- Support Assistant (X5, X6, H26)

Given("the model will look up the pipeline of the deal {string}") do |name|
  @scripted_llm.calls << ["list_deal_pipeline", { "deal_id" => Deal.find_by!(name:).id }]
  @cov_snapshot = [Deal.maximum(:updated_at), DealInvestor.maximum(:updated_at), DealActivity.maximum(:updated_at)]
end

Then("no deal, pipeline row or step was changed") do
  expect([Deal.maximum(:updated_at), DealInvestor.maximum(:updated_at), DealActivity.maximum(:updated_at)]).to eq(@cov_snapshot)
end

# ---- Phase 3: open-ended funds, side letters, fees -------------------------------------------------------

module McpDomainToolsSteps
  def cov_open_fund = Fund.find_by!(entity: @entity, name: "Golden Angels Open Fund")

  # A remittance of `investor` in `call`, with the fee lines CapitalRemittance#setup_call_fees records
  # (json_fields "<kind>_audit" → one [name, date, cents] list per call fee)
  def cov_remittance(call, investor, audit = {})
    # The investor's commitment in the call's fund (Ravi's is GA-7 in Fund I)
    commitment = CapitalCommitment.find_by(investor:, fund: call.fund) ||
                 FactoryBot.create(:capital_commitment, fund: call.fund, entity: call.entity, investor:,
                                                        folio_committed_amount_cents: 10_000_000_00, folio_id: "#{investor.investor_name.first(2).upcase}-1")
    remittance = CapitalRemittance.new(entity: call.entity, fund: call.fund, capital_call: call, investor:, capital_commitment: commitment,
                                       investor_name: investor.investor_name, status: "Pending", folio_id: commitment.folio_id)
    remittance.save!(validate: false)
    remittance.update_columns(json_fields: audit)
    remittance
  end
end

Given("Golden Angels has the open-ended fund {string}") do |name|
  @fund = FactoryBot.create(:fund, entity: @entity, name:, currency: "INR", unit_types: "A")
  make_fund_evergreen(@fund, @user)
end

Given("the open-ended fund has a 12-month lock-up, a 10% gate and payment instructions {string}") do |instructions|
  cov_open_fund.evergreen_fund_setting.update_columns(lock_up_months: 12, gate_pct: 10, payment_instructions: instructions)
end

Given("the open-ended fund has the NAVs:") do |table|
  fund = cov_open_fund
  table.hashes.each do |row|
    nav = FundNav.new(entity: @entity, fund:, unit_type: "A", nav_date: Date.iso8601(row["date"]), status: row["status"],
                      source: FundNav::SOURCES.first, nav_per_unit_cents: row["nav_per_unit"].delete(",").to_d * 100,
                      units_outstanding: row["units"].delete(",").to_d)
    nav.save!(validate: false)
  end
end

Given("the open-ended fund has dealing days {int} and {int} days ago") do |near, far|
  fund = cov_open_fund
  [near, far].each do |days|
    day = Date.current - days
    DealingDate.find_or_create_by!(fund:, date: day) do |dealing_date|
      dealing_date.entity = @entity
      dealing_date.cutoff_at = day.beginning_of_day - 5.days
      dealing_date.payment_timing = "before"
    end
  end
end

# H14 — a 1,000-unit redemption the gate part-filled: 600 dealt on an earlier day, the rest queued
Given("Ravi Menon asked to redeem {int} units of the open-ended fund and {int} were dealt") do |asked, dealt|
  fund = cov_open_fund
  earlier = DealingDate.find_or_create_by!(fund:, date: Date.current - 30) do |day|
    day.entity = @entity
    day.cutoff_at = (Date.current - 35).beginning_of_day
    day.payment_timing = "before"
  end
  queued = DealingDate.find_or_create_by!(fund:, date: Date.current + 30) do |day|
    day.entity = @entity
    day.cutoff_at = (Date.current + 25).beginning_of_day
    day.payment_timing = "before"
  end
  order = DealingOrder.new(entity: @entity, fund:, investor: cov_ravi, dealing_date: queued, unit_type: "A", kind: "redemption",
                           status: "partially_filled", units: asked, source: DealingOrder::SOURCES.first, received_at: 40.days.ago)
  order.save!(validate: false)
  fill = DealingFill.new(entity: @entity, fund:, dealing_date: earlier, dealing_order: order, kind: "redemption", unit_type: "A",
                         requested_units: asked, units: dealt, nav_per_unit_cents: 1_000_000)
  fill.save!(validate: false)
end

When("the MCP client calls {string} for the open-ended fund") do |tool|
  mcp_call_tool(tool, { "fund_id" => cov_open_fund.id })
end

When("the MCP client calls {string} for the open-ended fund with {string}") do |tool, json|
  mcp_call_tool(tool, { "fund_id" => cov_open_fund.id }.merge(JSON.parse(json)))
end

When("the MCP client calls {string} for the fund {string}") do |tool, name|
  fund = name == "Golden Angels Fund I" ? cov_fund_one : Fund.find_by!(name:)
  mcp_call_tool(tool, { "fund_id" => fund.id })
end

# -- Side letters

Given("the obligation {string} was fulfilled on {string}") do |title, date|
  ObligationFulfillment.create!(entity: @entity, side_letter_obligation: SideLetterObligation.find_by!(title:),
                                fulfilled_at: Date.iso8601(date), fulfilled_by_id: @user.id, fulfillment_method: "Emailed the report")
end

Given("Ravi Menon's side letter has {int} more obligations") do |count|
  side_letter = SideLetter.find_by!(capital_commitment: cov_ravi_commitment)
  count.times { |n| FactoryBot.create(:side_letter_obligation, side_letter:, entity: @entity, title: "Obligation #{n + 1}", owner_team: "ir") }
end

When("the MCP client calls {string} for Ravi Menon's side letter") do |tool|
  mcp_call_tool(tool, { "side_letter_id" => SideLetter.find_by!(capital_commitment: cov_ravi_commitment).id })
end

# -- Fees

Given("Golden Angels Fund I's class {string} has a {int}% management fee, {int}% setup fee and {int}% carry") do |name, mgmt, setup, carry|
  FundUnitSetting.create!(entity: @entity, fund: cov_fund_one, name:, management_fee: mgmt, setup_fee: setup, carry:)
end

Given("the capital call {string} collects {string} as {string} for {string} to {string}") do |call_name, fee, fee_type, from, to|
  call = CapitalCall.find_by!(name: call_name)
  CallFee.create!(entity: call.entity, fund: call.fund, capital_call: call, name: fee, fee_type:, start_date: Date.iso8601(from),
                  end_date: Date.iso8601(to), formula: false)
end

# H18 — Ravi's remittance with the lines the call recorded: amounts in rupees
Given("Ravi Menon's remittance in {string} has the fee lines {string} {int} and {string} {int}") do |call_name, capital_fee, capital_amount, other_fee, other_amount|
  date = "2026-09-30"
  cov_ravi_commitment
  cov_remittance(CapitalCall.find_by!(name: call_name), cov_ravi,
                 { "capital_fees_audit" => [[[capital_fee, date, capital_amount * 100]]],
                   "other_fees_audit" => [[[other_fee, date, other_amount * 100]]], "investment_amount_audit" => [],
                   "bank_account_note" => "never returned" })
end

Given("Ravi Menon's remittance in {string} has no fee lines") do |call_name|
  cov_ravi_commitment
  cov_remittance(CapitalCall.find_by!(name: call_name), cov_ravi)
end

Given("Blue Peak's investor {string} has a remittance in {string}") do |name, call_name|
  cov_remittance(CapitalCall.find_by!(name: call_name), Investor.find_by!(entity: @blue_peak, investor_name: name))
end

When("the MCP client calls {string} for the capital call {string}") do |tool, name|
  mcp_call_tool(tool, { "capital_call_id" => CapitalCall.find_by!(name:).id })
end

When("the MCP client calls {string} for the remittance of {string} in {string}") do |tool, investor_name, call_name|
  remittance = CapitalRemittance.find_by!(capital_call: CapitalCall.find_by!(name: call_name), investor_name:)
  mcp_call_tool(tool, { "capital_remittance_id" => remittance.id })
end

# -- X13: an investor of Golden Angels' open-ended fund, over MCP

Given("Golden Angels' investor {string} has an MCP token and can open the open-ended fund") do |name|
  investor = cov_investor_named(@entity, name)
  fund = cov_open_fund
  first_name, last_name = name.split(" ", 2)
  lp_firm = investor.investor_entity
  lp = FactoryBot.create(:user, entity: lp_firm, first_name:, last_name:)
  expect(lp.reload.curr_role).to eq("investor")
  AccessRight.create!(entity_id: @entity.id, owner: fund, access_to_investor_id: investor.id, metadata: "Investor")
  InvestorAccess.create!(entity: @entity, investor:, first_name:, last_name:, email: lp.email, granter: lp, approved: true)
  # The LP's own firm has MCP and the open-ended area on, so the lookup is offered and only its scope decides
  %i[enable_mcp enable_evergreen_funds enable_funds].each { |flag| lp_firm.permissions.set(flag) }
  lp_firm.save!(validate: false)
  setting = lp_firm.entity_setting || lp_firm.build_entity_setting
  setting.mcp_allowed_roles_list = ["investor"]
  setting.update!(mcp_enabled: true)
  cov_use_mcp_as(lp.reload)
end

# -- E7: a switch changed between two questions of one conversation

Then("the first question was not offered {string}") do |names|
  first = @scripted_llm.chats.find { |chat| chat.tools.any? }
  offered = first.tools.map(&:name)
  names.split(", ").each { |name| expect(offered).not_to include(name) }
end

Then("the first answer still says {string}") do |text|
  first = AgentChatMessage.where(role: "assistant").order(:id).first
  expect(first.content.to_s).to include(text)
end

# ---- Phase 4: fund ledger and financial statements -------------------------------------------------------

module McpDomainToolsSteps
  # A Golden Angels fund by name (Fund I via cov_fund_one; others created on first use)
  def cov_fund(name)
    return cov_fund_one if name == "Golden Angels Fund I"

    Fund.find_by(entity: @entity, name:) || FactoryBot.create(:fund, entity: @entity, name:, currency: "INR")
  end

  def cov_account(fund, name, account_type)
    FinancialStatementAccount.find_or_create_by!(entity: @entity, fund:, name:) { |account| account.account_type = account_type }
  end
end

# "Bank:asset:-10000, Bank charges:expense:10000" — rupees per line, created by `first_name` (the create audit)
Given("{string} prepared the {string} journal {string} on {string} with the lines {string}") do |first_name, status, description, date, lines|
  fund = cov_fund_one
  journal = FundLedgerJournal.new(entity: @entity, fund:, kind: "payment", journal_date: Date.iso8601(date), description:, status:)
  lines.split(", ").each do |spec|
    name, type, amount = spec.split(":")
    journal.lines.build(entity: @entity, fund:, account: cov_account(fund, name, type), amount_cents: amount.to_d * 100)
  end
  Audited.audit_class.as_user(cov_user(first_name)) { journal.save!(validate: false) }
end

Given("Golden Angels has {int} more journals on {string}") do |count, date|
  fund = cov_fund_one
  bank = cov_account(fund, "Bank", "asset")
  charges = cov_account(fund, "Bank charges", "expense")
  count.times do |n|
    journal = FundLedgerJournal.new(entity: @entity, fund:, kind: "payment", journal_date: Date.iso8601(date), description: "Payment #{n + 1}",
                                    status: "approved")
    journal.lines.build(entity: @entity, fund:, account: bank, amount_cents: -100_00)
    journal.lines.build(entity: @entity, fund:, account: charges, amount_cents: 100_00)
    journal.save!(validate: false)
  end
end

When("the MCP client calls {string} for Golden Angels Fund I from {string} to {string}") do |tool, from, to|
  mcp_call_tool(tool, { "fund_id" => cov_fund_one.id, "from_date" => from, "to_date" => to, "limit" => 100 })
end

# H20 — the checks the refresh job stores (FinancialStatementCalculator): amounts in cents
Given("{string} has the financial statement for {string} to {string} whose cash check found bank {int} vs statement {int}") do |fund_name, from, to, bank, statement|
  FinancialStatement.create!(entity: @entity, fund: cov_fund(fund_name), start_date: Date.iso8601(from), end_date: Date.iso8601(to),
                             status: "draft", unmapped_count: 0,
                             checks: [{ "key" => "balance", "status" => "passed", "diff" => "0.0" },
                                      { "key" => "cash", "status" => "warning", "diff" => ((bank - statement) * 100).to_s,
                                        "bank" => (bank * 100).to_s, "statement" => (statement * 100).to_s,
                                        "note" => "CapHive's Bank vs the bank statement" }])
end

Given("{string} has the financial statement for {string} to {string}") do |fund_name, from, to|
  FinancialStatement.create!(entity: @entity, fund: cov_fund(fund_name), start_date: Date.iso8601(from), end_date: Date.iso8601(to),
                             status: "draft")
end

When("the MCP client calls {string} for the {string} statement ending {string}") do |tool, fund_name, date|
  statement = FinancialStatement.find_by!(fund: cov_fund(fund_name), end_date: Date.iso8601(date))
  mcp_call_tool(tool, { "financial_statement_id" => statement.id })
end

Given("{string} may open only {string}") do |first_name, fund_name|
  AccessRight.create!(entity_id: @entity.id, owner: cov_fund(fund_name), user_id: cov_user(first_name).id, metadata: "Employee")
end
