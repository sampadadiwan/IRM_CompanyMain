# frozen_string_literal: true

# Steps for Jarvis reviews, phase 1 (docs/modules/ai/jarvis/jarvis_reviews_design.md): the capital call review.
#
# Gemini is never called. LlmService.ruby_llm_chat is replaced by a FakeReviewChat that records the model it was asked for, the brief and the
# data it was sent, and answers with a reply the scenario chose. The default reply is a "faithful writer": one finding per flag, written
# with the flag's own text and facts, built from the DATA block of the prompt (so the scenario does not hard-code fact ids).
module JarvisReviewSteps
  # What the writer would see and say, in place of Gemini
  class FakeReviewChat
    Reply = Struct.new(:content, :finish_reason)

    attr_reader :instructions, :prompt, :asked

    def initialize(&reply)
      @reply = reply
      @asked = 0
    end

    def with_instructions(text)
      @instructions = text
      self
    end

    # The writer asks for low thinking (JarvisReviewWriter#call); recorded so a scenario can see it
    attr_reader :thinking

    def with_thinking(**options)
      @thinking = options
      self
    end

    def ask(prompt)
      @asked += 1
      @prompt = prompt
      @reply.call(prompt)
    end
  end

  def jr_data(prompt) = JSON.parse(prompt[/<<<DATA\n(.*)\nDATA>>>/m, 1])

  # One finding per flag, in the order given, with the flag's text and fact ids; a clean section says "Nothing flagged."
  def jr_faithful(prompt)
    data = jr_data(prompt)
    sections = data["sections"].map do |title|
      flags = data["flags"].select { |flag| flag["section"] == title }
      findings = flags.map { |flag| { "text" => flag["text"], "fact_ids" => flag["fact_ids"] } }
      { "title" => title, "findings" => findings.presence || [{ "text" => "Nothing flagged.", "fact_ids" => [] }] }
    end
    first = data["flags"].first
    { "spoken" => first ? first["text"][/\A[^.]*\./] : "Nothing needs attention.", "sections" => sections,
      "questions" => ["Who will chase the investors who have not paid?"], "next_steps" => ["Verify the payments that are recorded but not verified."] }
  end

  # The scenario's changes to what the faithful writer wrote (a wrong number, an unknown fact id, markup)
  def jr_tweaks = (@jr_tweaks ||= [])

  def jr_reply_for(prompt)
    return @jr_raw.call(prompt) if @jr_raw

    reply = jr_faithful(prompt)
    jr_tweaks.each { |tweak| tweak.call(reply) }
    reply.to_json
  end

  # Replaces the chat the engine stubs (jarvis_deep_steps) with the review writer's
  def jr_install_writer!
    @jr_chat = FakeReviewChat.new { |prompt| FakeReviewChat::Reply.new(jr_reply_for(prompt), @jr_finish_reason) }
    @jv_models ||= []
    allow(LlmService).to receive(:ruby_llm_chat) do |**args|
      @jv_models << args[:model]
      @jr_chat
    end
  end

  def jr_call(name = "Call 4") = CapitalCall.find_by!(name: name)

  def jr_review = jv_run.reload.review

  def jr_findings = jr_review["sections"].flat_map { |section| section["findings"] }

  def jr_finding(fragment) = jr_findings.find { |finding| finding["text"].include?(fragment) } || raise("no finding with #{fragment.inspect}: #{jr_findings.pluck('text')}")

  def jr_yes?(word) = %w[yes true].include?(word)
end

World(JarvisReviewSteps)

# A call, its due date and its remittances, the way the call would have left them
Given("{string} has the call {string} of {string} due {int} days ago and approved, with these remittances:") do |firm, name, fund_name, days, table|
  fund = jarvis_fund(fund_name, firm)
  call = jarvis_call(fund, name)
  call.update_columns(due_date: days.days.ago.to_date, call_date: (days + 30).days.ago.to_date, approved: true, call_basis: "Percentage of Commitment")
  table.hashes.each do |row|
    remittance = jarvis_remittance(fund, call, row["investor"], row["called"].to_i)
    remittance.update_columns(collected_amount_cents: row["collected"].to_i * 100, verified: jr_yes?(row["verified"]), notification_sent: jr_yes?(row["notice sent"]),
                              percentage: (row["percentage"] || 10).to_d)
  end
  call.update_columns(call_amount_cents: call.capital_remittances.sum(:call_amount_cents),
                      collected_amount_cents: call.capital_remittances.where(verified: true).sum(:collected_amount_cents))
  @jr_firm = firm
end

Given("Gemini Flash writes a review that follows the flags") { jr_install_writer! }

Given("Gemini Flash changes {string} to {string} in every finding") do |from, to|
  jr_install_writer! unless @jr_chat
  jr_tweaks << lambda { |reply|
    reply["sections"].each { |section| section["findings"].each { |finding| finding["text"] = finding["text"].gsub(from, to) } }
  }
end

Given("Gemini Flash says {string} in its spoken line") do |text|
  jr_install_writer! unless @jr_chat
  jr_tweaks << ->(reply) { reply["spoken"] = text }
end

# The finding whose text contains the fragment, changed the way the scenario says (a flag's own wording is stable, fact ids are not)
def jr_finding_in(reply, fragment)
  reply["sections"].flat_map { |section| section["findings"] }.find { |finding| finding["text"].include?(fragment) } || raise("no finding with #{fragment.inspect}")
end

Given("Gemini Flash cites the fact {string} in the finding containing {string}") do |fact_id, fragment|
  jr_install_writer! unless @jr_chat
  jr_tweaks << ->(reply) { jr_finding_in(reply, fragment)["fact_ids"] = [fact_id] }
end

Given("Gemini Flash cites no fact in the finding containing {string}") do |fragment|
  jr_install_writer! unless @jr_chat
  jr_tweaks << ->(reply) { jr_finding_in(reply, fragment)["fact_ids"] = [] }
end

Given("Gemini Flash rewrites the finding containing {string} as {string}") do |fragment, text|
  jr_install_writer! unless @jr_chat
  jr_tweaks << ->(reply) { jr_finding_in(reply, fragment)["text"] = text }
end

Given("Gemini Flash replies with text that is not JSON") do
  jr_install_writer!
  @jr_raw = ->(_prompt) { "Sorry, I cannot do that." }
end

Given("Gemini Flash declines to answer") do
  jr_install_writer!
  @jr_finish_reason = :refusal
end

# A firm's stored Gemini key is the only way a review can run: the others are kept, so the scenario shows they are not used
Given("Demo Capital has no Gemini key but has an Anthropic key") do
  jarvis_setting("Demo Capital").update_columns(gemini_api_key: nil, anthropic_api_key: "test-anthropic-key")
end

When("Meera asks Jarvis to review the capital call {string}") do |name|
  jv_tool("start_review", { kind: "capital_call", id: jr_call(name).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the capital call with the id {int}") do |id|
  jv_tool("start_review", { kind: "capital_call", id: id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the capital call {string} of another firm") do |name|
  jv_tool("start_review", { kind: "capital_call", id: CapitalCall.find_by!(name: name).id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera asks Jarvis to review the capital distribution with the id {int}") do |id|
  jv_tool("start_review", { kind: "capital_distribution", id: id })
  @jr_told = @jarvis_json["for_model"]
end

When("Meera opens the page of the review") do
  page.driver.header("Accept", "text/html")
  visit(jarvis_deep_run_path(jv_run))
end

Then("Jarvis is answered {string}") { |words| expect(@jr_told.to_s).to include(words) }

Then("Jarvis is not told any figure") { expect(@jr_told.to_s).not_to match(/\d{2,}|₹|\$/) }

Then("the review is a review run") { expect(jv_run.profile).to eq("review") }

Then("the review has a {string} flag saying {string}") do |severity, text|
  flag = jr_review["flags"].find { |f| f["severity"] == severity && f["text"].include?(text) }
  expect(flag).to be_present, jr_review["flags"].map { |f| "#{f['severity']}: #{f['text']}" }.inspect
end

Then("the review has no flag saying {string}") do |text|
  expect(jr_review["flags"].pluck("text").grep(/#{Regexp.escape(text)}/)).to be_empty
end

Then("the review has a fact {string} dated {int} days ago") do |label, days|
  fact = jr_review["facts"].find { |f| f["label"] == label }
  expect(fact).to be_present, jr_review["facts"].pluck("label").inspect
  expect(fact["value"]).to eq(days.days.ago.to_date.iso8601)
end

Then("the review has no info flags") { expect(jr_review["flags"].pluck("severity")).not_to include("info") }

# The issue chips became the "Needs you" and "Data issues" lists (review layout, Dec 19, 2026); an info flag is in neither, it is
# under For information
ISSUE_ROWS = "[data-review-needs] [data-flag-severity], [data-review-data] [data-flag-severity]"
Then("the review page has no issue chip for {string}") do |text|
  expect(page).to have_no_css(ISSUE_ROWS, text: text)
  expect(page).to have_no_css("[data-review-needs] [data-flag-severity='info']")
end

Then("the review page has an issue chip for {string}") { |text| expect(page).to have_css(ISSUE_ROWS, text: text) }

Then("the review has a fact {string} with the value {string}") do |label, value|
  fact = jr_review["facts"].find { |f| f["label"] == label }
  expect(fact).to be_present, jr_review["facts"].pluck("label").inspect
  expect(fact["value"].to_s).to eq(value)
end

Then("the review finding {string} is {string}") do |fragment, state|
  expect(jr_finding(fragment)["state"]).to eq(state)
end

Then("the review finding {string} is {string} because {string}") do |fragment, state, reason|
  finding = jr_finding(fragment)
  expect([finding["state"], finding["reason"]]).to eq([state, reason])
end

Then("every finding of the review is verified") do
  expect(jr_findings.reject { |f| f["state"] == "verified" }).to be_empty
  expect(jr_findings).not_to be_empty
end

Then("the review has the sections {string}") { |titles| expect(jr_review["sections"].pluck("title")).to eq(titles.split(", ")) }

Then("the {string} section of the review does not say {string}") do |title, text|
  section = jr_review["sections"].find { |s| s["title"] == title }
  expect(section["findings"].pluck("text")).not_to include(text)
end

Then("the review's flag about {string} does not mention {string}") do |about, text|
  flags = jr_review["flags"].select { |f| f["text"].include?(about) }
  expect(flags).not_to be_empty
  expect(flags.pluck("text").grep(/#{Regexp.escape(text)}/)).to be_empty
end

Then("the {string} section of the review says {string}") do |title, text|
  section = jr_review["sections"].find { |s| s["title"] == title }
  expect(section["findings"].pluck("text")).to eq([text])
end

Then("the review's spoken line is the safe line") { expect(jr_review["spoken"]).to eq("Here's the review of #{jr_review['subject']}.") }

Then("the review's spoken line contains {string}") { |text| expect(jv_run.reload.spoken_text).to include(text) }

Then("the review's spoken line does not contain {string}") { |text| expect(jv_run.reload.spoken_text).not_to include(text) }

Then("the review has {int} questions and {int} next steps") do |questions, steps|
  expect([jr_review["questions"].size, jr_review["next_steps"].size]).to eq([questions, steps])
end

Then("the review writer was asked once for the model {string}") do |model|
  expect(@jr_chat.asked).to eq(1)
  expect(@jv_models).to eq([model])
end

Then("the review writer was not asked") do
  expect(@jr_chat&.asked.to_i).to eq(0)
end

Then("the review writer was given no tools") do
  expect(@jr_chat).not_to respond_to(:with_tool)
  expect(@jr_chat.instructions).to include("Never recommend any investment decision")
end

Then("the review writer's data does not mention {string}") { |text| expect(@jr_chat.prompt).not_to include(text) }

Then("the review run failed with {string}") do |key|
  run = jv_run.reload
  expect([run.status, run.failure]).to eq(["failed", key])
end

Then("the page shows the review marked {string}") do |text|
  expect(page).to have_css(".jv-review-finding[data-finding-state='not_checked']", text: text)
  expect(page).to have_content("Not checked")
end

# Folded parts count (the written review, For information): they are on the page, one click away
Then("the review page shows {string}") { |text| expect(page).to have_text(:all, text) }

Then("the review page has a {string} link") { |text| expect(page).to have_link(text) }

Then("the page shows the text {string} and no markup of it") do |text|
  expect(page).to have_text(:all, text)
  expect(page.html).not_to include(text)
  expect(page).not_to have_css("img[src='x']")
end

Then("the page lists the fact {string} under the finding") do |label|
  expect(page).to have_css(".jv-review-cites", text: label, visible: :all)
end

# The list tools cap at 500 rows; a small cap makes "N of M" visible with a handful of investors
Given("the review reads at most {int} remittances") { |count| stub_const("JarvisReviewPack::CapitalCall::LIST_LIMIT", count) }

# E11 — plain wording on an unapproved call
Given("the capital call {string} is not approved and no notice has been sent") do |name|
  call = CapitalCall.find_by!(name: name)
  call.update_columns(approved: false)
  call.capital_remittances.update_all(notification_sent: false)
end

# The firm's approval rule as diagnose_capital_call reports it, with its key in "about"; the rest of the tool's answer is the real one
Given("the call's check reports {string} saying {string}") do |about, message|
  allow_any_instance_of(JarvisReviewPack::CapitalCall).to receive(:read).and_wrap_original do |original, name, **args|
    result = original.call(name, **args)
    next result unless name == "diagnose_capital_call" && result.is_a?(Hash)

    result.merge("findings" => Array(result["findings"]) + [{ "about" => about, "message" => message, "severity" => "problem" }])
  end
end

Then("the review's notice flag names no investor") do
  flag = jr_review["flags"].find { |f| f["text"].start_with?("The call notice has not been sent") }
  expect(flag).to be_present
  expect(flag["text"]).not_to include("Named:")
end

# E12 — readable figures and plain words for the writer
Given("the call's check reports {string} saying a message of {int} sentences") do |about, count|
  message = Array.new(count) { |i| "Sentence number #{i + 1} of the check says something." }.join(" ")
  step %(the call's check reports "#{about}" saying "#{message}")
end

Then("the review writer's data shows the fact {string} as {string}") do |label, shown|
  fact = jr_writer_facts.find { |f| f["label"] == label }
  expect(fact).to be_present, jr_writer_facts.pluck("label").inspect
  expect(fact["display"]).to end_with(shown)
end

Then("the review writer's data shows the fact {string} written out") do |label|
  fact = jr_writer_facts.find { |f| f["label"] == label }
  expect(fact["display"]).to eq(I18n.l(Date.iso8601(fact["value"]), format: :long))
end

Then("the review's {string} fact ends at a sentence") do |label|
  fact = jr_review["facts"].find { |f| f["label"] == label }
  expect(fact).to be_present, jr_review["facts"].pluck("label").inspect
  expect(fact["value"].length).to be <= 400
  expect(fact["value"]).to end_with("says something.")
end

module JarvisReviewSteps
  # The facts as the writer was handed them (the JSON between the data markers)
  def jr_writer_facts
    JSON.parse(@jr_chat.prompt[/<<<DATA\n(.*)\nDATA>>>/m, 1])["facts"]
  end
end
