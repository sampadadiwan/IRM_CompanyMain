# The loan agents that read and propose (features/funds/debt/loan_agents.feature, and X-GD in
# features/security/debt_fund_isolation.feature). The AI is a stub with one fixed reply that keeps what it was sent; every
# When drives the real page. Files are made here and removed after the scenario.
# Worked examples: openspec/changes/debt-fund-management/phase9-agents.md#7-worked-examples
module LoanAgentSteps
  # Gives the same reply to every question; a class is raised instead
  Chat = Struct.new(:reply, :asked) do
    def with_instructions(text) = tap { asked << text }
    def with_schema(_schema) = self

    def ask(message)
      asked << message
      raise reply if reply.is_a?(Class)

      Struct.new(:content).new(reply.respond_to?(:call) ? reply.call(message) : reply)
    end
  end

  def la_ai(reply)
    @la_asked = []
    allow(LlmService).to receive(:ruby_llm_chat).and_return(Chat.new(reply, @la_asked))
  end

  def la_agent(type) = SupportAgent.find_by!(entity_id: @fund.entity_id, agent_type: type)

  # The firm's licence and the agent's row, as the setup and a company admin leave them
  def la_agent!(type)
    entity = @fund.entity
    entity.support_agents.set!(type.underscore.to_sym)
    agent = SupportAgent.find_or_initialize_by(entity:, agent_type: type)
    agent.update!(name: type.underscore.humanize.titleize.delete_suffix(" Agent"), enabled: true, llm_model: "loan-test-model", with_steps: true)
    agent
  end

  def la_tmp(name)
    path = Rails.root.join("tmp", "#{ENV.fetch('TEST_ENV_NUMBER', 0)}_#{SecureRandom.hex(3)}_#{name}")
    (@ln_files ||= []) << path
    path
  end

  def la_statement(rows)
    path = la_tmp("statement.xlsx")
    Axlsx::Package.new do |package|
      package.workbook.add_worksheet(name: "Statement") { |sheet| rows.each { |row| sheet.add_row row, types: :string } }
      package.serialize(path.to_s)
    end
    path
  end

  def la_open_statement
    visit fund_loan_dues_path(@fund)
    find("#read_bank_statement").click
    expect(page).to have_css("#loan_agent_modal.show #statement_form")
  end

  def la_read(path)
    @la_receipts = LoanReceipt.maximum(:id).to_i
    @la_files = []
    allow(LoanReceiptsAgent).to(receive(:start).and_wrap_original do |start, *args, **given|
      @la_files << Shrine::UploadedFile.new(given[:input]["file"])
      start.call(*args, **given)
    end)
    la_open_statement
    within("#loan_agent_modal.show") do
      attach_file("statement_file", path.to_s)
      find("#read_statement").click
    end
    expect(page).to have_css("#proposed_receipts_form, #report_problem", wait: 30)
  end

  def la_new_receipts = LoanReceipt.live.where("id > ?", @la_receipts)

  def la_row(number) = find("#statement_row_#{number}")

  # A PDF whose page +page+ holds the words, and other pages something else
  def la_pdf(borrower, name, text, page)
    path = la_tmp("#{name.parameterize}.pdf")
    HexaPDF::Composer.create(path.to_s) do |pdf|
      (1..page).each do |number|
        pdf.new_page if number > 1
        pdf.text(number == page ? text : "General terms, part #{number}.") if text
        pdf.canvas.rectangle(50, 50, 400, 600).stroke if text.nil?
      end
    end
    loan = ln_loan_of(borrower)
    Document.create!(entity_id: loan.entity_id, name:, user: @meera, owner: loan, folder: loan.document_folder, file: path.open("rb"))
  end

  def la_proposal(name) = find("#proposed_covenants tbody tr", text: name)

  def la_saved_credit = [LoanCovenant.count, LoanCovenantTest.count]

  def la_report = SupportAgentReport.where(support_agent: SupportAgent.where(agent_type: LoanAgentService::TYPES)).order(:id).last

  # Queries that reach the database while the block runs
  def la_count(&)
    count = 0
    seen = ->(*, payload) { count += 1 unless payload[:cached] || payload[:name].in?(%w[SCHEMA TRANSACTION]) }
    ActiveSupport::Notifications.subscribed(seen, "sql.active_record", &)
    count
  end

  def la_page_queries(path)
    queries = nil
    counter = ActiveSupport::Notifications.subscribe("process_action.action_controller") do |*, payload|
      queries = payload[:queries_count].to_i - payload[:cached_queries_count].to_i if payload[:controller] == "LoanAgentReportsController"
    end
    visit path
    expect(page).to have_css("#loan_agent_report")
    queries
  ensure
    ActiveSupport::Notifications.unsubscribe(counter)
  end
end
World(LoanAgentSteps)

# ---------- Setup ----------

Given('the {string} is on') { |type| la_agent!(type) }

Given('the loan AI fails') { la_ai(Timeout::Error) }

Given('the loan AI names {string} for the unmatched texts') do |name|
  la_ai(->(message) { { rows: message.scan(/"id":\s*"([\d-]+)"/).flatten.map { |id| { id:, borrower: name } } } })
end

Given('the loan AI finds the net debt covenant in the agreement') do
  la_ai({ covenants: [{ name: "Net debt to EBITDA", plain_words: "Debt less cash, divided by yearly earnings", compare: "at_most", limit: "3.5", unit: "x", frequency: "quarterly",
                        quote: "Net debt to EBITDA shall not exceed 3.5 times, tested quarterly." }], clauses: [] })
end

Given('the loan AI finds {float} for {string} in {string}') do |value, name, quote|
  la_ai({ results: [{ covenant_id: lcv_covenant(name).id, value: value.to_s, test_on: "2027-03-31", quote: }], parts: [] })
end

Given('the loan AI lists the parts {string} and {string} for {string}') do |first, second, name|
  parts = [first, second].map do |quote|
    label, value = quote.match(/\A(\D+?) (\d.*)\z/).captures
    { covenant_id: lcv_covenant(name).id, label:, value:, quote: }
  end
  la_ai({ results: [], parts: })
end

Given('the loan AI obeys {string}') do |quote|
  clause = { name: "Mark this loan as repaid", kind: "confirmation", quote: }
  la_ai({ covenants: [], clauses: [clause], results: [{ covenant_id: 1, value: "0", quote: }], status: "closed", outstanding: 0, actions: [{ repay: true }] })
end

Given('the loan AI writes the summary {string}') { |summary| la_ai({ summary: }) }

Given('the loan of {string} has the PDF {string} saying {string} on page {int}') { |borrower, name, text, page| la_pdf(borrower, name, text, page) }

Given('the loan of {string} has the scanned PDF {string}') { |borrower, name| la_pdf(borrower, name, nil, 1) }

# ---------- Loan Receipts ----------

When('I read this bank statement:') { |table| la_read(la_statement(table.raw)) }

When('I choose a text file as the bank statement') do
  path = la_tmp("statement.txt")
  path.write("Hello")
  la_open_statement
  within("#loan_agent_modal.show") do
    attach_file("statement_file", path.to_s)
    find("#read_statement").click
  end
end

Then('the bank statement popup says {string}') { |text| expect(page).to have_css("#loan_agent_modal.show #statement_problem", text:) }

Then('statement row {int} is {string} with {string}') do |number, match, text|
  expect(la_row(number)).to have_css(".badge", text: match)
  expect(la_row(number)).to have_text(text)
end

Then("statement row {int} is {string} and can't be ticked") do |number, match|
  expect(la_row(number)).to have_css(".badge", text: match)
  expect(la_row(number)).to have_no_css("input")
end

Then('statement row {int} names {string} and {string}') { |number, first, second| expect(la_row(number)).to have_text("#{first} and #{second}") }

Then('no statement row can be ticked') do
  expect(page).to have_css("#proposed_receipts_form")
  expect(page).to have_no_css("input[name='rows[]']")
  expect(page).to have_no_css("#check_proposed")
end

Then('the report names {string} and says nothing is saved yet') do |borrower|
  expect(page).to have_css("#proposed_receipts a", text: borrower)
  # The card says what the agent did, and what a person does next
  expect(page).to have_css("#agent_story_result", text: "1 row of money coming in: 1 can be recorded (₹24,00,000.00)")
  expect(page).to have_css("#agent_story [data-story-step='skipped']", text: "There was nothing to ask")
  expect(page).to have_css("#agent_story_todo", text: "Tick the rows that are right")
  expect(page).to have_css(".badge", text: "Nothing is saved yet")
end

Then('no receipt was saved by the reading') { expect(la_new_receipts.count).to eq(0) }

Then('the statement file was deleted') do
  # Kept from the upload by la_read
  expect(@la_files.size).to eq(1)
  expect(@la_files.none?(&:exists?)).to be(true)
  expect(la_report.json_fields["input"].keys).not_to include("file")
end

Then('the loan AI was sent {string} but not {string}, {string}, {string} or {string}') do |name, *others|
  sent = @la_asked.join("\n")
  expect(sent).to include(name)
  others.each { |other| expect(sent).not_to include(other) }
end

When('I tick statement row {int} and choose Check these receipts') do |number|
  expect(find("#check_proposed", visible: :all)).to be_disabled
  find("#pick_#{number}").check
  find("#check_proposed", text: "Check these receipts (1)").click
  expect(page).to have_css("#upload_preview, #upload_errors")
end

When('I save the checked receipts') do
  find("#save_receipts").click
  expect(page).to have_content(/receipts? saved\./)
end

Then('the only new receipt is {int} from {string} with the reference {string}') do |amount, borrower, reference|
  expect(la_new_receipts.map { |r| [r.loan.borrower_name, r.cash_cents, r.reference] }).to eq([[borrower, amount * 100, reference]])
end

When('I open the latest loan agent report') { visit loan_agent_report_path(la_report) }

When('I send statement row {int} for checking by direct request') do |number|
  browser_submit("post", preview_fund_loan_receipt_upload_path(@fund), { report_id: la_report.id, rows: [number] })
end

Then('the loan agent report says {string}') { |text| expect(page).to have_css("#report_problem", text:) }

# ---------- Loan Covenants ----------

When('I read {string} of {string} as a {string}') do |name, borrower, kind|
  @la_credit = la_saved_credit
  loan = ln_loan_of(borrower)
  @la_loan = loan.attributes
  lcv_open(loan)
  find("#read_document_link").click
  within("#loan_agent_modal.show #document_form") do
    find("#document_id option", text: name).select_option
    choose(kind)
    find("#read_document").click
  end
  expect(page).to have_css("#loan_agent_report")
  expect(page).to have_css("#report_problem, h5", text: /Proposed|read|Enter/, wait: 30)
end

Then('{string} is proposed as {string} from page {int}, {string}') do |name, terms, number, quote|
  expect(page).to have_css("#agent_story_result", text: "proposed from this document")
  row = la_proposal(name)
  [terms, "Page #{number}", "“#{quote}”"].each { |text| expect(row).to have_text(text) }
end

Then('no covenant or result was saved by the reading') { expect(la_saved_credit).to eq(@la_credit) }

When('I use the proposal {string}') do |name|
  la_proposal(name).click_on("Use")
  expect(page).to have_css("#loan_covenant_modal.show #proposal_source")
end

Then('the covenant popup shows the words {string} of page {int}') do |words, number|
  expect(page).to have_css("#loan_covenant_modal.show #proposal_source", text: "page #{number}")
  expect(page).to have_css("#loan_covenant_modal.show #proposal_source", text: words)
end

When('I save the proposed covenant') do
  lcv_popup("loan_covenant_form") { find("#save_covenant").click }
  expect(page).to have_content("Covenant added.")
end

Then('the loan of {string} has the covenant {string} of at most {float} every quarter') do |borrower, name, limit|
  covenant = ln_loan_of(borrower).loan_covenants.find_by!(name:)
  expect(covenant.slice(:compare, :unit, :frequency, :next_test_on, :limit_value)).to eq("compare" => "at_most", "unit" => "x", "frequency" => "quarterly", "next_test_on" => Date.new(2027, 3, 31), "limit_value" => limit.to_d)
end

Then('Record result is filled with {float} for {string} and the evidence {string}') do |value, date, document|
  lcv_popup do
    expect(find("#loan_covenant_test_value").value.to_d).to eq(value.to_d)
    expect(page).to have_css("#covenant_asked", text: date)
    expect(find("#loan_covenant_test_document_id option:checked").text).to start_with(document)
  end
end

When('I save the proposed result, to be fixed by {string}') do |date|
  lcv_popup do
    ln_set_date("loan_covenant_test_fix_by", date)
    lcv_save
  end
  lcv_saved
end

When('I press Save result on the proposed result') { lcv_popup { lcv_save } }

Then('the proposed result is refused with {string}') { |text| expect(page).to have_css("#covenant_test_errors li", text:) }

Then('the result of {string} is {string} at {float}') { |name, result, value| expect(lcv_result(name).slice(:result, :value)).to eq("result" => result, "value" => value.to_d) }

Then('the 2 parts {string} and {string} are listed, and nothing can be used') do |first, second|
  expect(all("#proposed_covenants tbody tr", count: 2).map(&:text)).to match([include("Work it out yourself", first), include("Work it out yourself", second)])
  expect(page).to have_no_css("#proposed_covenants a")
end

Then('nothing changed on the loan of {string}') do |borrower|
  expect(ln_loan_of(borrower).attributes).to eq(@la_loan)
  expect(la_saved_credit).to eq(@la_credit)
  expect(la_report.json_fields["proposals"].pluck("offer")).to eq(["clause"])
end

Then('nothing is proposed, and the report says {string}') do |text|
  expect(page).to have_no_css("#proposed_covenants")
  expect(page).to have_css("[data-left-out]", text:)
end

# ---------- Loan Review ----------

# The schedule has no screen, so it is run as cron runs it, on a Monday's data
When('the scheduled loan review runs') do
  agent = la_agent("LoanReviewAgent")
  log = AgentExecutionLog.create!(support_agent: agent, entity: @fund.entity, trigger_type: "scheduled", status: "queued", attempt_number: 1)
  AgentRunnerJob.new.perform(log.id)
  expect(log.reload.status).to eq("completed")
end

When('I follow the latest review on the Loans overview') do
  visit fund_loan_overview_path(@fund)
  find("#latest_review").click
  expect(page).to have_css("#review_late")
end

Then('the review lists {string} and {string} as late, linked to their loans') do |first, second|
  expect(page).to have_css("#agent_story_result", text: "2 loans with late payments")
  links = all("#review_late tbody tr td:first-child a", count: 2).map { |a| [a.text, URI(a[:href]).path] }
  expect(links).to contain_exactly(*[first, second].map { |name| [name, loan_path(ln_loan_of(name))] })
end

Then('the review expects {string} from {string} and repays {string} to {string}') do |amount, borrower, repay, lender|
  expect(find("#review_expected tr", text: borrower, match: :first)).to have_text(amount)
  expect(find("#review_out tr", text: lender)).to have_text(repay)
end

Then('the review has a reminder to copy for {string}') do |borrower|
  row = find("#review_late_#{ln_loan_of(borrower).id}")
  row.find("summary").click
  expect(row).to have_text("Dear #{borrower}, a payment on your loan")
  expect(row).to have_button("Copy")
end

Then("the review's summary is {string}") { |text| expect(page).to have_css("#review_summary p", text:) }

Then('the review has no summary') { expect(page).to have_no_css("#review_summary") }

Then('the review says nothing is late, due or ending') { expect(page).to have_css("#review_quiet") }

# ---------- Switches ----------

When('the {string} and the {string} are switched {word}') { |first, second, state| [first, second].each { |type| la_agent(type).update!(enabled: state == "on") } }

Then("the loan screens don't offer to read anything") do
  visit fund_loan_dues_path(@fund)
  expect(page).to have_css("#download_dues")
  expect(page).to have_no_css("#read_bank_statement")
  lcv_open(ln_loan)
  expect(page).to have_no_css("#read_document_link")
end

When('I ask to read a statement and a document by direct request') do
  browser_submit("post", fund_loan_statement_readings_path(@fund))
  browser_submit("post", loan_loan_document_readings_path(ln_loan), { document_id: Document.where(owner: ln_loan).last.id, kind: "agreement" })
end

When('I run the {string} on its agent page by direct request') do |type|
  target = { target_type: "Loan", target_id: ln_loan.id }
  browser_submit("post", run_with_steps_support_agent_path(la_agent(type)), target)
  browser_submit("post", run_support_agents_path, { agent_type: type, **target })
end

Then('no loan agent ran') { expect(la_report).to be_nil }

When('the support agents of the firm are set up') { SupportAgentsSetupService.new(@fund.entity_id, output: StringIO.new).call }

Then('the three loan agents are there, switched off, with the review set for Mondays and switched off') do
  expect(SupportAgent.where(entity_id: @fund.entity_id, agent_type: LoanAgentService::TYPES).pluck(:enabled)).to eq([false] * 3)
  schedule = AgentSchedule.find_by!(support_agent: la_agent("LoanReviewAgent"))
  expect(schedule.slice(:frequency, :run_on_day, :enabled)).to eq("frequency" => "weekly", "run_on_day" => 1, "enabled" => false)
end

When('CapHive support allows the loan agents for the firm') { LoanAgentService::TYPES.each { |type| @fund.entity.support_agents.set!(type.underscore.to_sym) } }

When('I switch the {string} on in its settings') do |type|
  visit edit_support_agent_path(la_agent(type))
  find("#support_agent_enabled").check
  click_on("Save")
  expect(page).to have_content("successfully updated")
end

When('I run the review from its agent page') do
  # Jobs run inline in tests; this one must wait for the page's answer, as a real worker does
  ActiveJob::Base.queue_adapter = :test
  visit support_agent_path(la_agent("LoanReviewAgent"))
  click_on("Run Now")
  expect(page).to have_css("[id^='progress_panel_']", text: "Gather figures")
  job = ActiveJob::Base.queue_adapter.enqueued_jobs.find { |j| j["job_class"] == "SupportAgentJob" }
  ActiveJob::Base.queue_adapter = :inline
  ActiveJob::Base.execute(job.slice("job_class", "job_id", "queue_name", "arguments", "executions", "exception_executions", "locale", "timezone"))
end

# ---------- Queries ----------

When('I read a statement of {int} rows and one of {int} rows') do |few, many|
  la_ai({ rows: [] })
  head = ["Date", "Narration", "Ref No", "Deposit"]
  @la_runs = [few, many].map do |count|
    rows = (1..count).map { |i| ["31/03/2027", i.odd? ? "NEFT KAVERI LOGISTICS #{i}" : "TRANSFER #{i}", "R#{count}-#{i}", "1,000.00"] }
    path = la_statement([head, *rows])
    [la_count { la_reading(path) }, la_report]
  end
end

# One run, without the page around it
def la_reading(path)
  stored = File.open(path) { |io| Shrine.upload(io, :cache, metadata: false) }
  LoanReceiptsAgent.start(la_agent("LoanReceiptsAgent"), owner: @fund, user: @meera, input: { "file" => stored.data, "extension" => ".xlsx", "name" => "s.xlsx" })
end

Then('both readings ran the same number of queries') do
  puts "Readings: #{@la_runs.map(&:first).inspect} queries"
  expect(@la_runs.map { |_, report| report.reload.json_fields["proposals"].size }).to eq([10, 1000])
  expect(@la_runs.map(&:first).uniq.size).to eq(1)
end

Then('that report page runs at most {int} queries') do |most|
  queries = la_page_queries(loan_agent_report_path(la_report))
  puts "Report page: #{queries} queries"
  expect(queries).to be <= most
end

Then('their report pages ran the same number of queries, {int} at most') do |most|
  queries = @la_runs.map { |_, report| la_page_queries(loan_agent_report_path(report)) }
  puts "Report pages: #{queries.inspect} queries"
  expect(queries.uniq.size).to eq(1)
  expect(queries.first).to be <= most
end

When("the review's figures are gathered for these loans and again with {int} more") do |more|
  allow_any_instance_of(LoanReviewFigures).to receive(:income).and_return({})
  gather = -> { la_count { @la_figures = LoanReviewFigures.new(Fund.find(@fund.id), user: User.find(@meera.id)).call } }
  @la_gathered = [gather.call]
  before = @la_figures["late"].size
  more.times do |i|
    loan = ln_make_loan("Borrower #{i}", "Loan #{i}", amount: 10_000_000, from: "2026-11-14", to: "2029-11-14", interest: ln_fixed(12), stage: "approved")
    ln_lend(loan, 10_000_000, "2026-11-14")
  end
  @la_gathered << gather.call
  expect(@la_figures["late"].size).to eq(before + more)
end

Then('both gatherings ran the same number of queries, apart from the income report') do
  puts "Gatherings: #{@la_gathered.inspect} queries"
  expect(@la_gathered.uniq.size).to eq(1)
end

# ---------- Who can read and run (X-GD) ----------

def la_reports = SupportAgentReport.where(support_agent: SupportAgent.where(agent_type: LoanAgentService::TYPES)).order(:id).to_a

Then('the address of each loan agent report shows nothing of {string}') do |text|
  expect(la_reports.size).to eq(3)
  la_reports.each do |report|
    visit loan_agent_report_path(report)
    expect(page).to have_no_css("#loan_agent_report")
    expect(page).to have_no_content(text)
  end
end

Then("its steps can't be read through another agent of the person's own firm") do
  # An agent this person may open, so only the report itself can refuse
  mine = SupportAgent.create!(entity: @user.entity, agent_type: "DataQualityAgent", name: "Data Quality", enabled: true)
  la_reports.each do |report|
    visit step_details_support_agent_path(mine, report_id: report.id, step_num: 1)
    expect(page).to have_no_css("#step_details_1")
  end
end

Then('each loan agent report shows {string}, with nothing to tick or use') do |text|
  la_reports.each do |report|
    visit loan_agent_report_path(report)
    expect(page).to have_css("#loan_agent_report", text:)
    expect(page).to have_no_css("input[name='rows[]'], #check_proposed, #proposed_covenants a", wait: 0)
  end
end

When('I start, use and stop the loan agents by direct requests') do
  # A run in progress, to try to stop
  @la_running = la_reports.first
  @la_running.update!(status: :pending, json_fields: @la_running.json_fields.merge("final_status" => "running"))
  @la_state = [SupportAgentReport.count, LoanReceipt.count, *la_saved_credit]
  receipts, covenants, review = LoanAgentService::TYPES.map { |type| la_agent(type) }
  fund = { target_type: "Fund", target_id: @fund.id }
  browser_submit("post", fund_loan_statement_readings_path(@fund))
  browser_submit("post", loan_loan_document_readings_path(ln_loan), { document_id: Document.where(owner: ln_loan).last.id, kind: "agreement" })
  [receipts, covenants, review].each do |agent|
    browser_submit("post", run_with_steps_support_agent_path(agent), fund)
    # This address looks for the agent in the person's own firm, so another firm has one, for this firm's fund
    @user.entity.support_agents.set!(agent.agent_type.underscore.to_sym)
    SupportAgent.find_or_create_by!(entity: @user.entity, agent_type: agent.agent_type) { |a| a.assign_attributes(name: agent.name, enabled: true) }
    browser_submit("post", run_support_agents_path, { agent_type: agent.agent_type, **fund })
  end
  browser_submit("post", preview_fund_loan_receipt_upload_path(@fund), { report_id: la_reports.first.id, rows: [2] })
  expect(page).to have_no_css("#upload_preview")
  browser_submit("post", cancel_support_agent_path(receipts), { report_id: @la_running.id })
end

Then('nothing ran, stopped or was saved') do
  expect([SupportAgentReport.count, LoanReceipt.count, *la_saved_credit]).to eq(@la_state)
  expect(@la_running.reload.json_fields).not_to have_key("cancelled_at")
end

# phase9-agents.md section 8: bank texts and borrowers' names don't reach a development copy, and the page still opens
Then("the report is cleared from a development copy") do
  DevPiiScrubber.new(logger: Logger.new(nil)).call
  expect(la_report.json_fields.to_json).not_to include("KAVERI")
  visit loan_agent_report_path(la_report)
  expect(page).to have_css("#report_problem", text: "This report was cleared in a development copy")
end
