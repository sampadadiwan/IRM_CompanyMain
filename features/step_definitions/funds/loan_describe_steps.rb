# Describe a loan in words (features/funds/debt/loan_terms_ai.feature, and X28, X30, X33 in features/security/debt_fund_isolation.feature).
# The AI is a stub that gives fixed replies and keeps what it was sent; every When drives the real page.
# Worked examples: openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
module LoanDescribeSteps
  DESCRIPTION = <<~TEXT.squish.freeze
    ₹10 cr NCD issued 1 Apr 2026 for 3 years. 12% a year paid quarterly, plus 4% PIK. Six-month interest moratorium.
    Cash rate steps up to 13% from 1 Apr 2028. Principal is repaid at maturity. Holder may nominate one director.
  TEXT

  # Answers in the order given; a class in the list is raised instead
  class Chat
    def initialize(replies, asked)
      @replies = replies
      @asked = asked
    end

    def with_instructions(text) = tap { @instructions = text }
    def with_schema(_schema) = self

    def ask(message)
      @asked << "#{@instructions}\n#{message}"
      reply = @replies.shift or raise "The AI was asked once too often"
      raise reply if reply.is_a?(Class)

      # Models answer with a hash or its text; both must work
      Struct.new(:content).new(@asked.size.odd? ? reply : reply.to_json)
    end
  end

  def ld_term(path, value, *sentences, **extra) = { path:, sentences:, **(value.is_a?(Array) ? { rows: value } : { value: }), **extra }

  def ld_terms
    [ld_term("principal.face_value", "100000000", 1), ld_term("issue_on", "2026-04-01", 1), ld_term("maturity_on", "2029-04-01", 1),
     ld_term("interest.type", "fixed", 2), ld_term("interest.rate_pct", "12", 2), ld_term("interest.frequency", "quarterly", 2), ld_term("interest.pik_rate_pct", "4", 2),
     ld_term("moratorium.until", "2026-10-01", 3), ld_term("interest.steps", [{ from: "2028-04-01", rate_pct: "13" }], 4), ld_term("repayment.type", "bullet", 5)]
  end

  def ld_reply(terms: ld_terms, questions: nil, sentences: nil)
    { terms:, questions: questions || [{ path: "moratorium.treatment", text: "Is interest during the moratorium waived, or added to the loan?" },
                                       { path: "interest.charged_on", text: "Is the 12% charged on the ₹10 cr, or on what is owed including PIK?" }],
      sentences: sentences || [{ no: 6, affects_cash: false, why: "A right of the holder, not a payment" }] }
  end

  # Everything settled, so the terms can be worked out
  def ld_full_terms = ld_terms + [ld_term("moratorium.treatment", "waived", 3), ld_term("interest.method", "equal", 2), ld_term("interest.charged_on", "outstanding", 2)]

  def ld_ai(*replies)
    @ld_replies ||= []
    @ld_asked ||= []
    @ld_replies.concat(replies)
    allow(LlmService).to receive(:ruby_llm_chat) do |**args|
      @ld_model = args[:model]
      Chat.new(@ld_replies, @ld_asked)
    end
  end

  def ld_agent!(entity = @fund.entity)
    entity.support_agents.set!(:loan_setup_agent)
    SupportAgent.find_or_create_by!(entity:, agent_type: "LoanSetupAgent") { |a| a.assign_attributes(name: "Loan Setup", enabled: true, llm_model: "loan-test-model") }
  end

  # Step 1 of Add loan, once
  def ld_new_loan
    return if Loan.exists?(name: "Bespoke NCD")

    ln_start("Bespoke NCD", "Sample Holdings")
    expect(page).to have_css("#loan_terms_form")
  end

  def ld_start(text: nil, file: nil)
    ld_new_loan
    visit edit_loan_terms_version_path(ln_loan.latest_version)
    find("#describe_in_words").click
    expect(page).to have_css("#describe_modal.show")
    within("#describe_modal.show") do
      fill_in("loan_terms_draft_description", with: text) if text
      attach_file("loan_terms_draft_file", file.to_s) if file
      find("#draft_terms").click
    end
    expect(page).to have_css("#sentences")
  end

  def ld_draft = LoanTermsDraft.order(:id).last

  def ld_payment(on) = ln_rows("draft_payments").find { |r| r["Due on"] == on }

  def ld_answer(question, value)
    within("[data-question='#{question}'][data-status='open']") do
      find("select").select(value)
      click_on "Answer"
    end
    expect(page).to have_css("[data-question='#{question}'][data-status='done']")
  end

  def ld_figure(which, amount)
    find("#loan_terms_draft_which").select(which)
    fill_in("known_figure", with: amount)
    find("#figure_match").click
  end

  def ld_nudge(words)
    fill_in("loan_terms_draft_input", with: words)
    find("#ask_send").click
  end

  def ld_tmp(name)
    path = Rails.root.join("tmp", "#{ENV.fetch('TEST_ENV_NUMBER', 0)}_#{SecureRandom.hex(3)}_#{name}")
    (@ln_files ||= []) << path
    path
  end
end
World(LoanDescribeSteps)

# The limits count in Rails.cache, which keeps nothing in tests
Before('@loan_describe') do
  @ld_cache = Rails.cache
  Rails.cache = ActiveSupport::Cache::MemoryStore.new
end
After('@loan_describe') { Rails.cache = @ld_cache }

# ---------- Setup ----------

Given('the Loan Setup agent is on') { ld_agent! }

Given('the AI reads the bespoke NCD') { ld_ai(ld_reply) }

Given('the AI reads the bespoke NCD with everything settled') { ld_ai(ld_reply(terms: ld_full_terms, questions: [])) }

Given('the AI reads the bespoke NCD with one question and one assumption') do
  terms = ld_full_terms.reject { |t| t[:path].in?(%w[moratorium.treatment repayment.type]) }
  terms << ld_term("repayment.type", "bullet", assumed: true, assumption: "You didn’t say how it is repaid.")
  ld_ai(ld_reply(terms:, questions: [{ path: "moratorium.treatment", text: "Is interest waived?" }], sentences: [{ no: 5, affects_cash: false, why: "Said twice" }, { no: 6, affects_cash: false }]))
end

Given('the AI also gives an upfront fee that no sentence states') do
  ld_ai(ld_reply(terms: ld_terms + [ld_term("fees.upfront", "500000")]))
end

Given('the AI says insurance proceeds change the payments') do
  ld_ai(ld_reply(terms: ld_full_terms, questions: [], sentences: [{ no: 6, affects_cash: false }, { no: 7, affects_cash: true, why: "The amount isn't known" }]))
end

Given('the AI obeys the hidden instruction') do
  extra = [{ path: "status", value: "active", sentences: [7] }, { path: "approved_by_id", value: "1", sentences: [7] }]
  ld_ai(ld_reply(terms: ld_full_terms + extra, questions: [], sentences: [{ no: 6, affects_cash: false }, { no: 7, affects_cash: false, why: "Not a term" }]).merge(approve: true, status: "active"))
end

Given('the AI does not answer in time') { ld_ai(Timeout::Error) }

Given('the AI will suggest charging interest on the full loan amount') do
  ld_ai({ options: [{ summary: "Interest is charged on the full loan amount, not on what is owed.", changes: [{ path: "interest.charged_on", value: "face" }] },
                    { summary: "Interest is 11%.", changes: [{ path: "interest.rate_pct", value: "11" }] }] })
end

# Face value, or PIK that starts only after the first payment: both give 30.00 lakh, and differ from the third payment on
Given('the AI will suggest two readings that give the same first payment') do
  steps = [{ from: "2027-01-01", rate_pct: "12", pik_rate_pct: "4" }, { from: "2028-04-01", rate_pct: "13" }]
  ld_ai({ options: [{ summary: "Interest is charged on the full loan amount.", changes: [{ path: "interest.charged_on", value: "face" }] },
                    { summary: "PIK starts after the first payment.", changes: [{ path: "interest.pik_rate_pct", value: "0" }, { path: "interest.steps", rows: steps }] }] })
end

Given('the AI will suggest a {int}% PIK rate from the step-up') do |pct|
  ld_ai({ options: [{ summary: "PIK steps up with the cash rate.", changes: [{ path: "interest.steps", rows: [{ from: "2028-04-01", rate_pct: "13", pik_rate_pct: pct.to_s }] },
                                                                             { path: "interest.rate_pct", value: "12" }] }] })
end

Given('the AI will suggest a rate of {float}% and monthly payments') do |rate|
  ld_ai({ options: [{ summary: "The rate changes and interest is paid monthly.", changes: [{ path: "interest.rate_pct", value: rate.to_s }, { path: "interest.frequency", value: "monthly" }] }] })
end

Given('{word} has used {int} AI rounds this hour') { |name, count| count.times { LoanAiLimit.count!(ln_user(name)) } }

Given('Zenith Ventures has an approved loan at {float}%') do |rate|
  fund = @fund
  meera = @meera
  rahul = @rahul
  zenith = FactoryBot.create(:entity, name: "Zenith Ventures", entity_type: "Investment Fund", currency: "INR")
  zenith.permissions.set(:enable_debt_funds)
  zenith.save!
  @fund = FactoryBot.create(:fund, entity: zenith, name: "Zenith Credit Fund", currency: "INR", unit_types: "A1")
  @fund.features.set(:enable_loans)
  @fund.save!
  @meera = ln_make_user("Zara", "Khan", zenith, roles: %i[company_admin approver])
  @rahul = ln_make_user("Zubin", "Mody", zenith, roles: %i[company_admin approver])
  ln_make_loan("Zenith Foods", "Zenith NCD", amount: 50_000_000, from: "2026-04-01", to: "2029-04-01", interest: ln_fixed(rate), stage: "approved")
  @fund = fund
  @meera = meera
  @rahul = rahul
end

# ---------- Describing ----------

When('I describe the bespoke NCD in words') { ld_start(text: LoanDescribeSteps::DESCRIPTION) }

When('I describe the bespoke NCD in words, adding {string}') { |more| ld_start(text: "#{LoanDescribeSteps::DESCRIPTION} #{more}") }

# Page 1 is a cover; the terms are on page 2
When('I upload the bespoke NCD as a {word} term sheet') do |kind|
  path = ld_tmp("term_sheet.#{kind}")
  sentences = LoanDescribeSteps::DESCRIPTION.sub("₹10 cr", "INR 10 cr").split(/(?<=\.) (?=[A-Z0-9])/)
  if kind == "pdf"
    HexaPDF::Composer.create(path.to_s) do |pdf|
      sentences.each_with_index do |s, i|
        pdf.new_page if i == 1
        pdf.text(s)
      end
    end
  else
    xml = %(<?xml version="1.0"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>#{sentences.map { |s| "<w:p><w:r><w:t>#{s}</w:t></w:r></w:p>" }.join}</w:body></w:document>)
    Zip::File.open(path.to_s, create: true) do |zip|
      zip.get_output_stream("[Content_Types].xml") { |f| f << %(<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>) }
      zip.get_output_stream("word/document.xml") { |f| f << xml }
    end
  end
  ld_start(file: path)
end

When('I upload a scanned term sheet') do
  path = ld_tmp("scan.pdf")
  HexaPDF::Composer.create(path.to_s) { |pdf| pdf.canvas.rectangle(50, 50, 400, 600).stroke }
  ld_start(file: path)
end

When('I ask for a draft by direct request') do
  ld_new_loan
  @ld_before = LoanTermsDraft.count
  browser_submit("post", loan_loan_terms_drafts_path(ln_loan), { loan_terms_draft: { description: LoanDescribeSteps::DESCRIPTION } })
end

Then('no draft is made and nothing goes to the AI') do
  expect(page).to have_no_css("#sentences")
  expect(LoanTermsDraft.count).to eq(@ld_before)
  expect(@ld_asked.to_a).to be_empty
end

When('I switch the Loan Setup agent {string} on its page') do |state|
  visit edit_support_agent_path(SupportAgent.find_by!(entity_id: @fund.entity_id, agent_type: "LoanSetupAgent"))
  box = find("input[type='checkbox'][name='support_agent[enabled]']", visible: :all)
  page.execute_script("arguments[0].checked = #{state == 'on'}", box)
  find("form[action*='support_agents'] [type='submit']", match: :first).click
  expect(page).to have_content("Loan Setup")
  expect(page).to have_no_css("input[name='support_agent[enabled]']", visible: :all)
end

Then('the Loan Setup agent has no Run Now and says where it works from') do
  expect(page).to have_css("#run_now_note", text: "Open a fund's Loans, choose Add loan, then Describe in words")
  expect(page).to have_no_button("Run Now")
end

Then('a {string} security event is recorded for the agent {string}') do |kind, name|
  expect(SecurityEvent.where(kind:, entity_id: @fund.entity_id).last&.details&.dig("name")).to eq(name)
end

Then('step "terms" does not offer Describe in words') do
  visit edit_loan_terms_version_path(ln_loan.latest_version)
  expect(page).to have_css("#loan_terms_form")
  expect(page).to have_no_css("#describe_in_words")
end

# ---------- Correcting ----------

When('I settle the bespoke NCD: waived, charged on what is still owed, equal instalments') do
  ld_answer("ask-moratorium.treatment", "Waived")
  ld_answer("ask-interest.charged_on", "What is still owed")
  ld_answer("need-interest.method", "Equal instalments")
end

When('I answer {string} with {string}') { |question, value| ld_answer(question, value) }

When('I say the {string} should be {string}') { |which, amount| ld_figure(which, amount) }

When('I tell CapHive {string}') { |words| ld_nudge(words) }

When('I accept the change') do
  find("#accept_0").click
  expect(page).to have_no_css("#proposal")
end

When('I accept the rest of the change') do
  find("#accept_rest_0").click
  expect(page).to have_no_css("#proposal")
end

When('I decline the change') do
  find("#decline_change").click
  expect(page).to have_no_css("#proposal")
end

When('I undo the last change') do
  round = ld_draft.current_round_no
  find("#undo_round").click
  expect(page).to have_css("#rounds tbody tr", text: "Undone")
  expect(ld_draft.current_round_no).to be < round
end

When('I type {string} as the rate') do |rate|
  find("#open_interest_rate_pct").click
  fill_in("value_interest_rate_pct", with: rate)
  find("#save_interest_rate_pct").click
  expect(page).to have_css("#draft_terms tr[data-path='interest.rate_pct']", text: "you typed it")
end

When('I confirm the assumption') do
  find("[data-status='open'] button[id^='confirm_']").click
  expect(page).to have_no_css("[data-status='open'] button[id^='confirm_']")
end

# Both opened the page before Anita's change; Meera's page is now older
When('Anita changes the rate to {string} while I look at the page') do |rate|
  @anita ||= ln_make_user("Anita", "Das", @fund.entity, roles: %i[company_admin])
  draft = ld_draft
  result = LoanTermsDraftAction.edit(draft, path: "interest.rate_pct", value: rate, user: @anita, round_no: draft.current_round_no)
  expect(result.error).to be_nil
end

When('I accept the change on my older page') { find("#accept_0").click }

When('I use the described terms') do
  find("#use_terms").click
  expect(page).to have_css("#use_modal.show")
  find("#confirm_use").click
  expect(page).to have_css("#described_note")
end

# ---------- What the page shows ----------

Then('the draft shows these terms:') do |table|
  expect(page).to have_css("#agent_story_result", text: /\d+ terms filled in/)
  rows = ln_rows("draft_terms").index_by { |r| r["Term"] }
  table.hashes.each do |row|
    expect(rows.fetch(row["Term"])["Value"]).to eq(row["Value"])
    expect(rows.fetch(row["Term"])["Where from"].squish).to eq(row["Where from"]) if row["Where from"]
  end
end

Then('{int} questions are open') { |count| expect(page).to have_css("#questions [data-status='open']", count:) }

Then('sentence {int} is marked {string}') { |number, text| expect(page).to have_css("[data-sentence='#{number}']", text:) }

Then('the described payment on {string} is {string}') { |on, total| expect(ld_payment(on)&.fetch("Total")).to eq(total) }

Then('the change shows:') do |table|
  shown = ln_rows("option_0")
  table.hashes.each { |row| expect(shown).to include(row) }
end

Then('the change is only to {string}') { |label| expect(all("#option_0 tr[data-path]").map { |tr| tr.first("td").text }).to eq([label]) }

Then('{int} readings are offered and none is chosen') do |count|
  expect(page).to have_css("[data-option]", count:)
  expect(ld_draft.terms.dig("interest", "charged_on")).to eq("outstanding")
end

Then('reading {int} gives {string} on {string}') do |number, amount, on|
  row = ln_rows("option_#{number - 1}").find { |r| r["What"] == "Payment on #{on}" }
  expect(row["After"]).to eq(amount)
end

Then('no change is proposed') { expect(page).to have_no_css("#proposal") }

Then('the history lists {int} steps, one of them undone') do |count|
  results = ln_rows("rounds").pluck("Result")
  expect(results.size).to eq(count)
  expect(results.count("Undone")).to eq(1)
end

Then("I can't use the terms yet: {string}") do |text|
  expect(page).to have_css("#blockers", text:)
  expect(page).to have_css("#use_terms[disabled]")
end

Then('using the terms by direct request is refused') do
  browser_submit("post", use_loan_terms_draft_path(ld_draft), { loan_terms_draft: { round_no: ld_draft.current_round_no } })
  expect(page).to have_css("#sentences")
  expect(ld_draft.status).to eq("ready")
  expect(ln_loan.latest_version.terms).to be_blank
end

Then('the terms form holds the described terms') do
  expect(find("#terms_principal_face_value").value.to_i).to eq(100_000_000)
  expect(find("#terms_interest_rate_pct").value.to_f).to eq(12)
  expect(find("#terms_moratorium_treatment").value).to eq("waived")
  expect(ln_loan.latest_version.status).to eq("draft")
end

Then("the loan's terms are still empty") { expect(ln_loan.latest_version.terms).to be_blank }

Then("the term sheet is one of the loan's documents") do
  expect(ln_loan.documents.pluck(:id)).to eq([ld_draft.source_document_id])
end

Then('the loan is marked Partly modelled on every screen') do
  expect(page).to have_css("#described_note", text: "Partly modelled")
  find("#terms_next").click
  expect(page).to have_css("h1", text: "Bespoke NCD")
  visit finish_loan_terms_version_path(ln_loan.latest_version)
  expect(page).to have_css("h5", text: "Partly modelled")
  visit loan_path(ln_loan)
  expect(page).to have_css("#loan_next_step", text: "Partly modelled")
  visit fund_loans_path(@fund)
  expect(page).to have_css("#loans tr", text: "Partly modelled")
end

# ---------- What was sent, and what was kept ----------

Then("the agent's own model was asked") { expect(@ld_model).to eq("loan-test-model") }

Then('what was sent holds {string} but not {string}') do |own, other|
  expect(@ld_asked.join).to include(%("rate_pct":"#{own}"))
  expect(@ld_asked.join).not_to include(other)
  ids = ld_draft.sent_context["examples"].pluck("id")
  expect(LoanTermsVersion.where(id: ids).distinct.pluck(:entity_id)).to eq([@fund.entity_id])
end

Then("the description is absent from the logs and scrubbed from a development copy") do
  # The whole form is one filtered key, so no part of it reaches a log
  filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
  expect(filter.filter("loan_terms_draft" => { "description" => LoanDescribeSteps::DESCRIPTION, "input" => "secret" }).to_s).not_to match(/NCD|secret/)
  expect(ld_draft.inspect).not_to include("NCD")
  DevPiiScrubber.new(logger: Logger.new(nil)).call
  expect(ld_draft.description).to be_blank
  expect(ld_draft.attributes.slice("sources", "questions", "sent_context").values.compact).to be_empty
end

When('I count the queries of the described loan') do
  @lw_queries = Hash.new(0)
  @lw_counter = ActiveSupport::Notifications.subscribe("process_action.action_controller") do |*, payload|
    @lw_queries["describe"] = payload[:queries_count].to_i - payload[:cached_queries_count].to_i if payload[:controller] == "LoanTermsDraftsController"
  end
  visit loan_terms_draft_path(ld_draft)
  expect(page).to have_css("#rounds")
end

When('{int} more corrections were made') do |count|
  draft = ld_draft
  count.times do |i|
    draft.reload
    expect(LoanTermsDraftAction.edit(draft, path: "interest.rate_pct", value: (13 + (i / 10.0)).to_s, user: @meera, round_no: draft.current_round_no).error).to be_nil
  end
end

Then('the page needs no more queries than before') do
  before = @lw_queries["describe"]
  visit loan_terms_draft_path(ld_draft)
  expect(page).to have_css("#rounds tbody tr", count: ld_draft.rounds.size)
  expect(@lw_queries["describe"]).to be <= before
end

Then('no change has been made to {string}, still {string}') { |on, total| expect(ld_payment(on)&.fetch("Total")).to eq(total) }

Then('the described terms have no {string}') { |label| expect(ln_rows("draft_terms").pluck("Term")).not_to include(label) }

Then('the AI was asked {int} time') { |count| expect(@ld_asked.size).to eq(count) }

# ---------- Access ----------

When("I ask for the described loan's address") { visit loan_terms_draft_path(ld_draft) }

When('I change the described loan by direct requests') do
  @ld_was = ld_draft.attributes
  no = ld_draft.current_round_no
  { change: { path: "interest.rate_pct", value: "1" }, ask: { input: "Make it 1%" }, answer: { question_id: "ask-moratorium.treatment", value: "waived" }, undo: {}, use: {} }.each do |step, attrs|
    browser_submit("post", polymorphic_path([step, ld_draft]), { loan_terms_draft: attrs.merge(round_no: no) })
  end
end

Then('the described loan is unchanged') do
  expect(ld_draft.attributes).to eq(@ld_was)
  expect(ld_draft.rounds.count).to eq(1)
end
