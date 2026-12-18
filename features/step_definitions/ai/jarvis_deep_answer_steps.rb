# frozen_string_literal: true

# Steps for add-jarvis-slow-brain phase 5 (answer checks): a deep run's lookups are written the way JarvisCallRefs keeps them (Redis result +
# read-log row), a canned draft goes through the real filter and JarvisDeepChecks, and the evidence call is a stub. No model is called.
module JarvisDeepAnswerSteps
  K1 = <<~MD
    ## Summary
    Kotak pays more because of the side letter.
    ## Spoken
    Kotak pays more because their side letter sets the rate at two and a quarter percent, not two. With a small late-close adjustment that comes to ₹31,50,000.00, which matches the ledger.
    ## Key figures
    - **Charged:** ₹31,50,000.00 [c5]
    - **Rate:** 2.25% [c7]
    - **Committed:** ₹56,00,00,000.00 [c1]
    - **Adjustment:** −₹25,890.41 [c6]
    ## Key points
    - Rate is 2.25%, not the fund's 2%: side letter §4 [c7, c8]
    - The charged amount matches the ledger [c5]
    - A late-close adjustment was applied [c6]
    - The commitment is the base [c6]
    **Verdict:** Matches — side letter rate [c5]
  MD

  LOOKUPS = {
    "c1" => ["list_capital_commitments", { "committed_amount_cents" => 56_000_000_000 }],
    "c5" => ["list_account_entries", { "amount_cents" => 315_000_000 }],
    "c6" => ["recompute_account_entry", { "adjustment" => -25_890.41, "days" => 92 }],
    "c7" => ["list_side_letters", { "rate" => 0.0225 }],
    "c8" => ["list_side_letters", { "section" => "4" }]
  }.freeze

  FakeChat = Struct.new(:reply) do
    def with_instructions(*) = self
    def with_thinking(*) = self
    def respond_to?(name, *) = %i[with_thinking].include?(name) || super

    def ask(body)
      raise Timeout::Error if reply == :timeout

      count = body.scan(/^Point (\d+):/).flatten.map(&:to_i)
      verdicts = count.map { |n| { "n" => n, "supported" => Array(reply).exclude?(n) } }
      Struct.new(:content).new(verdicts.to_json)
    end
  end

  def da_run
    @da_run ||= begin
      jv_queue_only!
      jv_route("Why is Kotak's fee different?")
      jv_approve_by_click
      jv_run
    end
  end

  def da_run!
    @da_lookups ||= LOOKUPS.transform_values(&:dup)
    run = da_run
    refs = JarvisCallRefs.new(run)
    @da_lookups.each do |ref, (tool, result)|
      SupportAssistantRead.create!(user: @user, entity: @user.entity, request_id: run.request_id, tool: tool, outcome: "ok", code_rev: "t", call_ref: ref)
      refs.send(:store, ref, result.to_json)
    end
    run
  end
end
World(JarvisDeepAnswerSteps)

Given("canned draft K1") { @da_draft = JarvisDeepAnswerSteps::K1.dup }
Given("lookup {string} returns {string}") do |ref, json|
  @da_lookups ||= JarvisDeepAnswerSteps::LOOKUPS.transform_values(&:dup)
  @da_lookups[ref] = [@da_lookups.fetch(ref).first, JSON.parse(json)]
end
Given("the draft has {string} replaced by {string}") { |from, to| @da_draft = @da_draft.sub(from, to) }
Given("the draft's Spoken is {string}") do |text|
  @da_draft = @da_draft.sub(/(## Spoken\n).*?\n(?=##)/m) { "#{Regexp.last_match(1)}#{text}\n" }
end
Given("the evidence check says every point is supported") { allow(LlmService).to receive(:ruby_llm_chat).and_return(JarvisDeepAnswerSteps::FakeChat.new([])) }
Given("the evidence check marks point {int} unsupported") { |n| allow(LlmService).to receive(:ruby_llm_chat).and_return(JarvisDeepAnswerSteps::FakeChat.new([n])) }
Given("the evidence check times out") { allow(LlmService).to receive(:ruby_llm_chat).and_return(JarvisDeepAnswerSteps::FakeChat.new(:timeout)) }

# The engine filters before it saves the answer; the checks start from the filtered text
When("the answer checks run on the draft") do
  run = da_run!
  JarvisDeepChecks.call(run, SupportAssistantAnswerFilter.new.call(@da_draft))
  @da_run = run.reload
end

Then("the key figure {string} is {string}") { |label, state| expect(@da_run.key_figures.find { |f| f["label"] == label }["state"]).to eq(state) }
Then("the key figure {string} is sourced from {string}") { |label, src| expect(@da_run.key_figures.find { |f| f["label"] == label }["source_label"]).to eq(src) }
Then("the key point {int} is {string}") { |n, state| expect(@da_run.key_points[n - 1]["state"]).to eq(state) }
Then("the key point {int} reads {string}") { |n, text| expect(@da_run.key_points[n - 1]["text"]).to include(text) }
Then("the key point {int} does not mention {string}") { |n, text| expect(@da_run.key_points[n - 1]["text"]).not_to include(text) }
Then("the spoken text is kept") { expect(@da_run.spoken_text).to include("Kotak pays more") }
Then("the spoken text is {string}") { |text| expect(@da_run.spoken_text).to eq(text) }
Then("the checked verdict is {string}") { |text| expect(@da_run.verdict).to eq(text) }
Then("there are no key figures and no key points") { expect([@da_run.key_figures, @da_run.key_points]).to eq([[], []]) }
Then("the read for {string} records the figure {string}") do |ref, value|
  expect(SupportAssistantRead.find_by!(request_id: @da_run.request_id, call_ref: ref).figures.keys).to include(value)
end

# ── Retention and scrubbing (E379) ──
def da_stocked_run(created_at)
  jv_make_run(status: "done", created_at: created_at).tap do |run|
    run.update_columns(spoken_text: "Kotak pays more", key_points: [{ "text" => "Rate 2.25%" }], key_figures: [{ "label" => "Charged", "value" => "₹31,50,000.00" }])
  end
end

Given("Meera has an old deep run of {int} days ago holding a question, a spoken script, points and figures") do |days|
  JarvisSession.where(id: jv_session.id).update_all(created_at: (days + 1).days.ago)
  da_stocked_run(days.days.ago - 1.hour)
end

Given("Meera has a deep run from today holding a question, a spoken script, points and figures") { @da_keep = da_stocked_run(Time.current) }

Then("Meera has {int} deep run(s)") { |count| expect(JarvisDeepRun.where(user_id: @user.id).count).to eq(count) }

# The scrubber refuses anything but a development database, so the test only proves the column list and the SQL it runs
When("the development scrubber runs on the deep run tables") do
  scrubber = DevPiiScrubber.allocate
  scrubber.instance_variable_set(:@connection, ActiveRecord::Base.connection)
  scrubber.instance_variable_set(:@fakes, {})
  DevPiiScrubber::COLUMNS.slice("jarvis_deep_runs", "jarvis_deep_offers", "support_assistant_reads").each do |table, columns|
    columns.each { |column, kind| scrubber.send(:scrub_column, table, column, kind) }
  end
end

Then("Meera's remaining deep run holds no question, spoken script, points or figures") do
  run = @da_keep.reload
  expect([run.question, run.spoken_text, run.key_points, run.key_figures]).to eq(["", nil, {}, {}])
end
