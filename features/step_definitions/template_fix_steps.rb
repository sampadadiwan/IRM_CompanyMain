# Steps for the Support Assistant's template fix (openspec/changes/add-sablon-template-check, phase 4):
# features/ai/support_assistant/template_fix.feature and the fix rows of
# features/security/template_check_security.feature.
#
# The model is scripted (features/support/scripted_llm.rb); the fix tool, the reference, the transaction and
# the notifier are real. A scripted apply reads its reference when the call is made, from the previews the
# fix tool returned so far in the scenario (even earlier in the same turn, X19).

module TemplateFixStepHelpers
  # Every reference the app kept for a fix proposal in this scenario, oldest first. The preview's result no longer
  # carries it (the model never sees it): it is kept in the answer's metadata.
  def tfx_references
    AgentChatMessage.where(role: "assistant").order(:id).flat_map do |message|
      kept = message.metadata.to_h["pending_template_fix"]
      kept.is_a?(Hash) ? kept.values : []
    end
  end

  # The last fix result (preview or apply) of the last question
  def tfx_last_result
    @scripted_llm.last_results.rfind { |name, _| name == "fix_document_template" }&.last
  end

  def tfx_template(name)
    Document.find_by!(name:, template: true)
  end

  def tfx_copies(name)
    Document.where("name LIKE ?", "#{name} (before fix %")
  end

  def tfx_digest(document)
    Digest::SHA256.hexdigest(document.file.read)
  end
end
World(TemplateFixStepHelpers)

# ── The model's script ──────────────────────────────────────────────────────────────────────────

# Each turn's lookups are scripted afresh (the earlier turn's would run again otherwise)
Given("the model's next turn starts afresh") do
  @scripted_llm.calls.clear
end

# S-6 Rule A — after a failed turn, the next one works
Given("the AI service works again") do
  @scripted_llm.error = nil
end

Given("the model will preview a fix of the template {string}") do |name|
  template = tfx_template(name)
  # Kept for "has not changed": the file as it was before any fix
  @tfx_before ||= { id: template.file.id, digest: tfx_digest(template), problems: TemplateCheck.current_for(template)&.problem_count }
  @scripted_llm.calls << ["fix_document_template", { "document_id" => template.id, "mode" => "preview" }]
end

Given("the model will preview a fix of the other firm's template") do
  @scripted_llm.calls << ["fix_document_template", { "document_id" => @tca_other_template.id, "mode" => "preview" }]
end

# H14 — the reference of the newest preview, read when the call is made
Given("the model will apply the fix it previewed for {string}") do |name|
  document_id = tfx_template(name).id
  @scripted_llm.calls << ["fix_document_template", -> { { "document_id" => document_id, "mode" => "apply", "reference" => tfx_references.last } }]
end

# B8 — what a real model does: the preview's reference exists only in that turn's tool result, which the next turn's
# history (saved answer text only) does not hold, and the answer check would blank it. So the call carries NO
# reference and reads nothing from earlier results; the app keeps the proposal itself.
Given("the model will apply the fix for {string} without a reference") do |name|
  document_id = tfx_template(name).id
  @scripted_llm.calls << ["fix_document_template", { "document_id" => document_id, "mode" => "apply" }]
end

# B8 — a real model in the confirm turn has only the saved text: apply with no document_id either
Given("the model will apply the fix without a document ID") do
  @scripted_llm.calls << ["fix_document_template", { "mode" => "apply" }]
end

Then("the overwrite warning names the document ID of {string}") do |name|
  expect(sa_last_answer.content).to include("document ID #{tfx_template(name).id}")
end

# E53 — the reference of the n-th preview
Given("the model will apply the fix from preview {int} for {string}") do |number, name|
  document_id = tfx_template(name).id
  @scripted_llm.calls << ["fix_document_template", -> { { "document_id" => document_id, "mode" => "apply", "reference" => tfx_references.fetch(number - 1) } }]
end

# X14 — a reference signed for Meera and this template, but in another chat
Given("the model will apply a fix reference for {string} made in another chat") do |name|
  template = tfx_template(name)
  reference = Rails.application.message_verifier(:template_fix).generate(
    { "document_id" => template.id, "user_id" => @user.id, "chat_session_id" => -1, "file_id" => template.file.id,
      "request_id" => "an-earlier-turn", "nonce" => SecureRandom.uuid },
    purpose: :template_fix, expires_in: 15.minutes
  )
  @scripted_llm.calls << ["fix_document_template", { "document_id" => template.id, "mode" => "apply", "reference" => reference }]
end

# ── People and time ─────────────────────────────────────────────────────────────────────────────

# H15 — the template was uploaded by a colleague, not by Meera
Given("{string} of my firm uploaded the template {string}") do |full_name, name|
  first_name, last_name = full_name.split(" ", 2)
  uploader = FactoryBot.create(:user, entity: @entity, first_name:, last_name:)
  uploader.add_role(:employee)
  (@tfx_users ||= {})[full_name] = uploader
  tfx_template(name).update_column(:user_id, uploader.id)
end

# E54, X16 — "{int} minutes and {int} seconds pass" is mobile_api_steps.rb's (travel)

# X17 — someone replaces the file through the app between preview and reply (stored as uploaded)
Given("someone else replaces the file of the template {string} with {string}") do |name, file|
  tfx_template(name).update!(file: File.open(tc_file(file), "rb"), skip_template_check: true)
end

When("{string} asks the Support Assistant {string}") do |name, question|
  log_in(tc_user(name))
  sa_ask(question)
end

# ── Outcomes ────────────────────────────────────────────────────────────────────────────────────

# H13 — the warning the app wrote, under the answer, as written
Then("the answer shows the overwrite warning for {string}") do |name|
  content = sa_last_answer.content
  expect(content).to include("⚠ This will overwrite the live template \"#{name}\"")
  expect(content).to include("Reply \"yes, overwrite\" to go ahead.")
  expect(page).to have_content("This will overwrite the live template")
end

# B8 — the signed reference stays out of the answer text
Then("the answer holds no fix reference") do
  expect(tfx_references).not_to be_empty
  tfx_references.each { |reference| expect(sa_last_answer.content).not_to include(reference) }
  expect(sa_last_answer.metadata["pending_template_fix"].values).to eq([tfx_references.last])
end

# C2 — a model that fills the optional reference with something made up or copied from history ("[removed]")
Given("the model will apply the fix for {string} with the reference {string}") do |name, reference|
  document_id = tfx_template(name).id
  @scripted_llm.calls << ["fix_document_template", { "document_id" => document_id, "mode" => "apply", "reference" => reference }]
end

# The newest answer kept a proposal (what the next turn's apply reads)
Then("the last answer kept a fix proposal") do
  expect(sa_last_answer.metadata["pending_template_fix"]).to be_present
end

# X20 — a later turn that kept the same proposal (as if the model offered it again unchanged): the nonce is what
# stops the second apply, not Rule A
Given("the newest answer keeps the proposal of the one before it") do
  answers = AgentChatMessage.where(role: "assistant").order(:id).to_a
  kept = answers.reverse.map { |m| m.metadata.to_h["pending_template_fix"] }.find(&:present?)
  newest = answers.last
  newest.update!(metadata: newest.metadata.to_h.merge("pending_template_fix" => kept))
end

Then("the overwrite warning says {string}") do |text|
  expect(sa_last_answer.content).to include(text)
end

Then("the answer shows no overwrite warning") do
  expect(sa_last_answer.content).not_to include("This will overwrite the live template")
end

# X20 (lld › Transactions) — the fix's check row is the last write: failing it once rolls back the copy and
# the replaced file
Given("saving the next fix fails after its before-fix copy is made") do
  failed = false
  allow(TemplateCheck).to receive(:record!).and_wrap_original do |original, *args, **kwargs|
    if kwargs[:source] == "fix" && !failed
      failed = true
      raise ActiveRecord::StatementInvalid, "injected failure"
    end
    original.call(*args, **kwargs)
  end
end

# Nothing saved: same file (still readable, same bytes), no before-fix copy, no fix row
Then("the template {string} has not changed") do |name|
  template = tfx_template(name)
  expect(template.file.id).to eq(@tfx_before.fetch(:id))
  expect(tfx_digest(template)).to eq(@tfx_before.fetch(:digest))
  expect(tfx_copies(name)).to be_empty
  expect(TemplateCheck.where(document_id: template.id, source: "fix")).to be_empty
end

# H9, H14, E50 — the fixed file is the template's, its stored check says what is left
Then("the template {string} has the fixed file with {int} problem(s) left") do |name, count|
  template = tfx_template(name)
  expect(template.file.id).not_to eq(@tfx_before.fetch(:id))
  check = TemplateCheck.current_for(template)
  expect(check.source).to eq("fix")
  expect(check.problem_count).to eq(count)
  # The file re-checked from storage agrees with the stored row
  expect(template.file.download { |file| SablonTemplateCheck.call_file(file.path) }.problem_count).to eq(count)
end

Then("the fix made {int} change(s) without changing a word") do |count|
  result = tfx_last_result
  expect(result[:changes].size).to eq(count), "changes: #{result[:changes]}"
  before, after = result[:words].scan(/\d+/).map(&:to_i)
  expect(before).to eq(after)
end

Then("the fix left {string} for a person") do |text|
  expect(tfx_last_result[:remaining].to_s + tfx_last_result[:could_not_fix_safely].to_s).to include(text)
end

# E40, E49, E51, E52, X17 — no copy was made
Then("there is no before-fix copy of {string}") do |name|
  expect(tfx_copies(name)).to be_empty
end

# H14, H16 — the old file kept once, as a copy that is not a template and is never generated from
Then("the old file of {string} is kept as a before-fix copy that is not a template") do |name|
  copies = tfx_copies(name).to_a
  expect(copies.size).to eq(1)
  copy = copies.first
  expect(copy.template).to be(false)
  expect(copy.owner_tag).to be_nil
  expect(copy.from_template_id).to be_nil
  expect(tfx_digest(copy)).to eq(@tfx_before.fetch(:digest))
  expect(TemplateCheck.current_for(tfx_template(name)).before_fix_document_id).to eq(copy.id)
end

Then("the before-fix copy of {string} was used by no generation") do |name|
  expect(Document.where(from_template_id: tfx_copies(name).select(:id))).to be_empty
end

Then("the history of the template {string} says {string}") do |name, text|
  expect(tfx_template(name).audits.reorder(:id).last.comment).to eq(text)
end

# H15
Then("{string} has a template fixed alert {string}") do |full_name, text|
  messages = Noticed::Notification.where(recipient: @tfx_users.fetch(full_name)).includes(:event).map(&:message)
  expect(messages.join(" | ")).to include(text)
end

# E61
Then("no template fixed alert was sent") do
  expect(Noticed::Event.where(type: "TemplateFixedNotifier")).to be_empty
end

# The security feature's signed-in Meera, with the Support Assistant switched on for her firm (as the
# Support Assistant features' own background does)
Given("the Support Assistant is on for my firm") do
  @entity ||= @user.entity
  @user.add_role(:employee)
  @sa_agent = FactoryBot.create(:support_agent, entity: @entity, agent_type: "CustomerSupportAgent", name: "Customer Support",
                                                enabled: true, json_fields: { "chat_config" => { "enabled" => true } })
  @agent = @sa_agent
  enable_support_assistant!(@entity)
  sa_build_copy
end

# ── Review of PR 2005 ───────────────────────────────────────────────────────────────────────────

module TemplateFixReviewHelpers
  # The fixer's temp folders on this machine
  def tfx_tmp_dirs
    Dir.glob(File.join(Dir.tmpdir, "template-fix-*"))
  end
end
World(TemplateFixReviewHelpers)

# X23 — remembered before the fix runs, so only this scenario's folders are compared
Given("the fixer's temp folders are counted") do
  @tfx_tmp_before = tfx_tmp_dirs
end

Then("no fixed copy is left in the temp folder") do
  expect(tfx_tmp_dirs - @tfx_tmp_before).to be_empty
end

# X22 — the fixer's final word check refuses its own result (a backstop the rules never reach by design)
Given("the fixer's word check would refuse the fix") do
  allow_any_instance_of(SablonFieldReader).to receive(:words_outside_fields).and_wrap_original do |original, *args|
    words = original.call(*args)
    # The file as first read keeps its words; every later read has one more, so the final check differs
    @tfx_reads = (@tfx_reads || 0) + 1
    @tfx_reads == 1 ? words : words + ["changed"]
  end
end

# E66 — the name the warning promised for the old file
Then("the overwrite warning names the old file") do
  @tfx_promised_copy = sa_last_answer.content[/kept as "([^"]+)"/, 1]
  expect(@tfx_promised_copy).to be_present
end

Then("the before-fix copy has the name the warning gave") do
  expect(tfx_copies(@tfx_promised_copy.split(" (before fix").first).pluck(:name)).to eq([@tfx_promised_copy])
end

# E67 — one generated document's e-signature: "cancelled" or "sent"
Given("{int} document(s) from {string} has/have the e-signature status {string}") do |count, name, status|
  Document.where(from_template_id: tfx_template(name).id).order(:id).limit(count)
          .where(esign_status: [nil, ""]).find_each { |doc| doc.update_columns(sent_for_esign: true, esign_status: status) }
end
