# Steps for the Support Assistant's template lookup (openspec/changes/add-sablon-template-check, phase 3):
# features/ai/support_assistant/template_check.feature and features/api/mcp_check_document_template.feature.
#
# Templates are made with template_check_steps.rb's "the fund has the template … made from …" (stored without a
# check row, so the lookup checks it: E48); commitments with template_kyc_verification_steps.rb's
# "the fund has a commitment from … whose KYC is …".

module TemplateCheckAssistantStepHelpers
  # The template named (the first made, unless the fund is given)
  def tca_template(name, fund: nil)
    scope = Document.where(name:, template: true)
    scope = scope.where(owner: fund) if fund
    scope.order(:id).first!
  end

  # The record a step names: "Delta LLP's commitment", "Delta LLP's KYC", "the fund", "a capital call",
  # "Zeta LLP's commitment at the other firm"
  def tca_record(description)
    case description
    when /\A(.+)'s commitment at the other firm\z/ then ["CapitalCommitment", @tca_other_commitments.fetch(Regexp.last_match(1)).id]
    when /\A(.+)'s commitment\z/ then ["CapitalCommitment", tkv_commitment(Regexp.last_match(1)).id]
    when /\A(.+)'s KYC\z/ then ["InvestorKyc", tkv_commitment(Regexp.last_match(1)).investor_kyc_id]
    when "the fund" then ["Fund", @fund.id]
    # E45 — any id: the type has no record check, so the record is never read
    when "a capital call" then ["CapitalCall", 1]
    else raise "no record for #{description}"
    end
  end
end
World(TemplateCheckAssistantStepHelpers)

# ── Records ─────────────────────────────────────────────────────────────────────────────────────

# E57 — a PDF marked as a template (stored as it is: the upload check covers Word files only)
Given("the fund has the PDF template {string}") do |name|
  Document.create!(entity: @fund.entity, name:, user: @user, owner: @fund, owner_tag: "Commitment Template", template: true,
                   folder: @fund.document_folder, file: Rails.public_path.join("sample_uploads/Offer_1_SPA.pdf").open("rb"))
end

# E58 — a second fund of the same firm with a template of the same name
Given("the firm's second fund {string} has the template {string} made from {string}") do |fund_name, name, file|
  fund = FactoryBot.create(:fund, entity: @fund.entity, name: fund_name)
  Document.create!(entity: fund.entity, name:, user: @user, owner: fund, owner_tag: "Commitment Template", template: true,
                   folder: fund.document_folder, file: File.open(tc_file(file), "rb"), skip_template_check: true)
end

# X10, X12 — another firm's fund, template and commitment (none of them visible to Meera)
Given("another firm has the template {string} made from {string} and a commitment from {string}") do |name, file, investor_name|
  entity = FactoryBot.create(:entity, name: "Blue Peak", entity_type: "Investment Fund")
  fund = FactoryBot.create(:fund, entity:, name: "Blue Peak Fund")
  user = FactoryBot.create(:user, entity:)
  @tca_other_template = Document.create!(entity:, name:, user:, owner: fund, owner_tag: "Commitment Template", template: true,
                                         folder: fund.document_folder, file: File.open(tc_file(file), "rb"),
                                         skip_template_check: true)
  investor = FactoryBot.create(:investor, entity:, investor_entity: FactoryBot.create(:entity, name: investor_name, entity_type: "Family Office"))
  (@tca_other_commitments ||= {})[investor_name] = FactoryBot.create(:capital_commitment, fund:, investor:)
end

# ── The model's script ──────────────────────────────────────────────────────────────────────────

Given("the model will load the guide {string}") do |name|
  @scripted_llm.calls << ["load_skill", { "skill_name" => name }]
end

Given("the model will look up the template {string}") do |name|
  @scripted_llm.calls << ["check_document_template", { "document_id" => tca_template(name).id }]
end

Given("the model will look up the template named {string}") do |name|
  @scripted_llm.calls << ["check_document_template", { "document_name" => name }]
end

Given("the model will look up the other firm's template") do
  @scripted_llm.calls << ["check_document_template", { "document_id" => @tca_other_template.id }]
end

# H12, E43–E45, X11, X12 — with a record
Given("the model will look up the template {string} for {string}") do |name, description|
  record_type, record_id = tca_record(description)
  @scripted_llm.calls << ["check_document_template", { "document_id" => tca_template(name).id, "record_type" => record_type,
                                                       "record_id" => record_id }]
end

# ── Outcomes ────────────────────────────────────────────────────────────────────────────────────

# E48 — the lookup stored the result it worked out
Then("the template {string} has a stored check from the Support Assistant") do |name|
  check = TemplateCheck.current_for(tca_template(name))
  expect(check&.source).to eq("assistant")
  expect(check.user_id).to eq(@user.id)
end

# H12, E44 — one condition's value in the record check
Then("the record check says {string} is {string}") do |field, value|
  result = @scripted_llm.last_results.filter_map { |tool, r| JSON.parse(r.to_s) if tool == "check_document_template" }.last
  conditions = result.dig("record_check", "conditions").to_h { |row| [row["field"], row["value"]] }
  expect(conditions[field]).to eq(value), "conditions: #{conditions}"
end

# X11 — the record check ran no write
Then("{string}'s commitment was not changed") do |name|
  commitment = @tkv_commitments.fetch(name)
  expect(commitment.reload.updated_at).to eq(@tca_updated_at.fetch(name))
end

Given("{string}'s commitment was last changed a day ago") do |name|
  commitment = tkv_commitment(name)
  commitment.update_column(:updated_at, 1.day.ago.change(usec: 0))
  (@tca_updated_at ||= {})[name] = commitment.reload.updated_at
end

# H12 — the lookup's text holds no KYC values (the custom field's own value, the investor's PAN)
Then("the lookup {string} returned no value of {string}'s KYC") do |tool, name|
  kyc = tkv_commitment(name).investor_kyc
  text = @scripted_llm.last_results.select { |t, _| t == tool }.map { |_, r| r.to_s }.join("\n")
  [kyc.PAN, kyc.full_name, kyc.json_fields&.dig("ubo_no").then { |v| "\"#{v}\"" }].compact_blank.each do |value|
    expect(text).not_to include(value)
  end
end

# E56 — an external MCP client calls the lookup by the template's id
When("the MCP client checks the template {string}") do |name|
  mcp_call_tool("check_document_template", { "document_id" => tca_template(name).id })
end

# E56 — the row the lookup stored for the MCP user
Then("the template {string} has a stored check from the assistant lookup") do |name|
  expect(TemplateCheck.current_for(tca_template(name))&.source).to eq("assistant")
end

# ── Review of PR 2005 ───────────────────────────────────────────────────────────────────────────

# E44 — the KYC named by its own single-table class (IndividualKyc / NonIndividualKyc), as a client may send it
Given("the model will look up the template {string} for {string}'s KYC by its own type") do |name, investor|
  kyc = InvestorKyc.find(tkv_commitment(investor).investor_kyc_id)
  # An LLP's KYC is a non-individual one (the factory leaves the subclass unset)
  kyc.update_column(:type, "NonIndividualKyc") if kyc.type.blank? || kyc.type == "InvestorKyc"
  kyc = InvestorKyc.find(kyc.id)
  @tca_kyc_type = kyc.type
  @scripted_llm.calls << ["check_document_template", { "document_id" => tca_template(name).id, "record_type" => kyc.type,
                                                       "record_id" => kyc.id }]
end

Then("that KYC's own type is not InvestorKyc") do
  expect(@tca_kyc_type).to be_present
  expect(@tca_kyc_type).not_to eq("InvestorKyc")
end

# E68 — the answer as saved (the text the answer check produced)
Then("the saved answer has {string}") do |text|
  expect(sa_last_answer.content).to include(text)
end

Then("the saved answer does not have {string}") do |text|
  expect(sa_last_answer.content).not_to include(text)
end
