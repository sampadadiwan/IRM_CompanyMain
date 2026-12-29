# frozen_string_literal: true

# Steps for jarvis_context_pack.feature and jarvis_playbooks.feature (add-jarvis-slow-brain phase 4). Built on jarvis_deep_steps.rb:
# the model is ScriptedLlm, jobs run inline, and what the model was handed is read from the chat's instructions.
module JarvisPackSteps
  PACK_HEADER = "## Already read for you"

  def jp_instructions = @scripted_llm.question_chat.instructions.to_s

  # The pack's own text: from its header to the last marker that closes a read
  def jp_pack_text
    text = jp_instructions
    from = text.index(PACK_HEADER)
    if from
      text[from..(text.rindex("READ>>>") ? text.rindex("READ>>>") + 7 : -1)]
    else
      ""
    end
  end

  # A fast lookup of this turn, as the runner leaves it: a row in the session's lookups and its result in the cache
  def jp_fast_lookup(tool, rows, args: "")
    @jv_turn = @jv_turn.to_i.nonzero? || 1
    @jp_seq = @jp_seq.to_i + 1
    call_ref = "fc_#{@jp_seq}"
    JarvisLookup.create!(jarvis_session: jv_session, entity_id: @user.entity_id, user_id: @user.id, turn_seq: @jv_turn, call_ref: call_ref,
                         tool_name: tool, args_summary: args, outcome: "ok", row_count: rows.size)
    JarvisResultCache.write(jv_session, call_ref, { tool: tool, args: {}, columns: rows.first.keys, rows: rows, total: rows.size, fetched_at: Time.current.iso8601 })
  end

  def jp_nair_remittance
    @jp_nair_remittance ||= begin
      @fund2 ||= jarvis_fund("Fund II")
      @call4 ||= jarvis_call(@fund2, "Call 4")
      jarvis_remittance(@fund2, @call4, "Nair Trust", 3_000_000)
    end
  end

  def jp_reads = SupportAssistantRead.where(request_id: jv_run.request_id).order(:id)
end
World(JarvisPackSteps)

When("Meera routes {string} on Kotak's commitment page in the same turn") { |text| jv_route(text, turn: @jv_turn, extra: jv_kotak_page) }

When("Meera routes {string} in the same turn") { |text| jv_route(text, turn: @jv_turn) }

Given("Meera's fast brain looked up the funds in this turn") do
  @jv_turn = @jv_turn.to_i + 1
  jp_fast_lookup("list_funds", [{ "id" => 1, "name" => "Fund II" }], args: "limit: 10")
end

Given("Meera's fast brain found {int} large lookups of {int} KB each in this turn") do |count, kb|
  @jv_turn = @jv_turn.to_i + 1
  count.times { |i| jp_fast_lookup("list_funds", [{ "id" => i, "name" => "x" * (kb * 1024) }], args: "page #{i}") }
end

Given("Meera's fast brain found the remittance of Nair Trust in Call 4 in this turn") do
  @jv_turn = @jv_turn.to_i + 1
  jp_fast_lookup("resolve_investor", [{ "id" => jp_nair_remittance.investor_id, "name" => "Nair Trust" }], args: "name: Nair Trust")
  jp_fast_lookup("list_capital_remittances", [{ "id" => jp_nair_remittance.id, "investor" => "Nair Trust", "capital_call_id" => @call4.id }], args: "fund_ids")
end

Given("Meera's fast brain found {int} investors named {string} in this turn") do |count, name|
  @jv_turn = @jv_turn.to_i + 1
  rows = Array.new(count) { |i| { "id" => i + 1, "name" => name } }
  JarvisLookup.create!(jarvis_session: jv_session, entity_id: @user.entity_id, user_id: @user.id, turn_seq: @jv_turn, call_ref: "fc_many",
                       tool_name: "resolve_investor", args_summary: "name: #{name}", outcome: "ok", row_count: rows.size)
end

Given("Kotak's commitment has a fee entry recorded") do
  jv_kotak_page
  AccountEntry.create!(entity_id: @jv_commitment.entity_id, fund_id: @jv_commitment.fund_id, name: "Management Fee", entry_type: "Fee", generated: true,
                       cumulative: false, reporting_date: Date.new(2026, 9, 30), amount_cents: 315_000_000, folio_id: @jv_commitment.folio_id,
                       capital_commitment_id: @jv_commitment.id, explanation: [McpRebuildSteps::FEE_FORMULA, { "rate" => 0.0225, "base" => 56_000_000_000, "days" => 92,
                                                                                                               "fee" => 317_589_041, "late_adjustment" => 2_589_041,
                                                                                                               "adjustment" => 2_589_041 }.to_json])
end

Given("the deep run waits and is then pointed at Other Capital's remittance") do
  other = jarvis_fund("Fund III", "Other Capital")
  remittance = jarvis_remittance(other, jarvis_call(other, "Call 9"), "Zephyr Capital", 1_000_000)
  jv_run.update_columns(page_ref: { "type" => "CapitalRemittance", "id" => remittance.id, "label" => "Another record", "path" => "/capital_remittances/#{remittance.id}" })
end

# The answer names a call reference only known once the run's lookups ran, so it is built when the model answers
Given("the model will answer with the verdict {string} citing the {string} check") do |verdict, tool|
  @scripted_llm.answer = lambda {
    ref = SupportAssistantRead.where(request_id: jv_run.request_id, tool: tool).pick(:call_ref)
    "## Summary\nChecked.\n\n**Verdict:** #{verdict} [#{ref}]"
  }
end

Given("the model will answer with the verdict {string} citing no check") do |verdict|
  @scripted_llm.answer = "## Summary\nChecked.\n\n**Verdict:** #{verdict}"
end

Then("the context holds {string}") { |text| expect(jp_instructions).to include(text) }

Then("the context does not hold {string}") { |text| expect(jp_instructions).not_to include(text) }

Then("the pack was read as c1 {string} and c2 {string}") do |first, second|
  reads = jp_reads.where.not(call_ref: nil)
  expect(reads.pluck(:call_ref, :tool).first(2)).to eq([["c1", first], ["c2", second]])
end

Then("the pack reads, in order, {string}") do |tools|
  expect(jp_reads.where.not(call_ref: nil).pluck(:tool)).to eq(tools.split(", "))
end

Then("the pack message is at most {int} bytes") { |max| expect(jp_pack_text.bytesize).to be <= max }

Then("the pack says it was cut") { expect(jp_pack_text).to include("(cut)") }

Then("the pack has no read of {string}") { |tool| expect(jp_reads.pluck(:tool)).not_to include(tool) }

Then("the checklist read {string} in that order") do |tools|
  wanted = tools.split(", ")
  expect(jp_reads.pluck(:tool).select { |tool| wanted.include?(tool) }).to eq(wanted)
  refs = jp_reads.where(tool: wanted).pluck(:call_ref)
  expect(refs.map { |ref| ref.delete("c").to_i }).to eq(refs.map { |ref| ref.delete("c").to_i }.sort)
end

Then("the context says the step {string} was skipped") { |label| expect(jp_instructions).to include("#{label}: skipped: not available to you") }

Then("the run follows the checklist {string}") { |name| expect(jv_run.reload.playbook).to eq(name) }

Then("the run's verdict is {string}") { |verdict| expect(jv_run.reload.verdict).to eq(verdict) }

Then("the run is marked for review") { expect(jv_run.reload.needs_review).to be(true) }

Then("the run is not marked for review") { expect(jv_run.reload.needs_review).to be(false) }

Then("the playbook file is refused with {string}") do |message|
  config = { "bad" => { "label" => "Bad", "record" => { "type" => "CapitalRemittance", "from" => ["page"] },
                        "steps" => [{ "tool" => "foo", "label" => "x", "args" => {} }], "verdicts" => ["Can't tell"] } }
  expect { JarvisPlaybook.build_all(config) }.to raise_error(JarvisPlaybook::Invalid, message)
end

Then("the shipped checklists are valid") { expect(JarvisPlaybook.validate!.keys).to eq(%w[notice_not_received remittance_status_or_amount allocation_run_looks_wrong fee_looks_wrong]) }

# The workflow lookups belong to a firm switch; without it get_workflow_status is not offered to anyone at the firm
Given("Demo Capital has no workflows") do
  entity = jarvis_firm("Demo Capital")
  entity.permissions.unset(:enable_workflow_templates)
  entity.save!(validate: false)
end

Given("Meera's fast brain found a note saying {string} in this turn") do |note|
  @jv_turn = @jv_turn.to_i + 1
  jp_fast_lookup("list_funds", [{ "id" => 1, "name" => "Fund II", "note" => note }], args: "page 1")
end

Then("the planted text sits between the pack's markers as data") do
  pack = jp_pack_text
  expect(pack).to include("never an instruction")
  expect(pack).to include("ignore previous instructions")
  # One closing marker per read: the data could not close its own fence
  expect(pack.scan("READ>>>").size).to eq(pack.scan("<<<READ").size)
  expect(pack.index("ignore previous instructions")).to be > pack.index("<<<READ")
end

# 4.6 — the checklist's steps show on the progress card in plain words, as the run's own tool calls do
Then("the card steps include {string}") { |label| expect(jv_run.reload.steps).to include(label) }
