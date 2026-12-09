# Steps for the Template Check features (openspec/changes/add-sablon-template-check/business-rules.md):
# features/documents/template_check_upload.feature, template_check_rules.feature,
# template_check_sablon_drift.feature, template_check_backfill.feature, template_check_generation.feature,
# features/security/template_check_security.feature.
#
# Template files are built per scenario from the named fixtures in
# test/fixtures/sablon_check/sablon_check_fixtures.rb (outside features/, so workers don't load them twice).
require Rails.root.join("test/fixtures/sablon_check/sablon_check_fixtures").to_s

module TemplateCheckStepHelpers
  # A scratch folder for this scenario's files
  def tc_dir
    @tc_dir ||= Rails.root.join("tmp", "template_check", SecureRandom.hex(6)).to_s.tap { |dir| FileUtils.mkdir_p(dir) }
  end

  # The path of a fixture template, a file the test makes up (X1, X3, E7), or a sample upload (a PDF)
  def tc_file(name)
    case name
    when "not_a_word_file"
      File.join(tc_dir, "#{name}.docx").tap { |path| File.write(path, "This is plain text, not a Word file") }
    when "zip_without_body"
      File.join(tc_dir, "#{name}.docx").tap do |path|
        Zip::OutputStream.open(path) { |zip| zip.put_next_entry("hello.txt") && zip.write("hello") }
      end
    when "too_large"
      File.join(tc_dir, "#{name}.docx").tap do |path|
        Zip::OutputStream.open(path) do |zip|
          zip.put_next_entry("word/document.xml", nil, nil, Zip::Entry::STORED)
          zip.write(Random.new(1).bytes(26 * 1024 * 1024))
        end
      end
    when /\.pdf\z/
      Rails.public_path.join('sample_uploads', name).to_s
    else
      SablonCheckFixtures.write(name, tc_dir)
    end
  end

  # A user made by this file's steps, or by security_h6_h7_h9_h10_h18_steps.rb's ("company admin of another firm")
  def tc_user(name)
    @tc_users&.dig(name) || api_users.fetch(name)
  end

  def tc_template(name)
    Document.find_by!(name:)
  end

  # Fills the open document form's file field and waits for the direct upload
  def tc_attach(path)
    attach_file("files[]", File.absolute_path(path), make_visible: true)
    wait_for_upload(path)
  end

  # The fund page's Actions › New Template form, filled with a name and a file; `template` sets the toggle
  def tc_new_document(file, name, template: true)
    visit(fund_path(@fund))
    click_on("Actions")
    find("#fund_setup_action_menu").hover
    click_on("New Template")
    fill_in("document_name", with: name)
    tc_attach(tc_file(file))
    if template
      toggle_on("document_template")
    elsif find("#document_template", visible: :all).checked?
      # E4 — turned off by clicking its switch (the checkbox itself is hidden)
      find("label.ios-toggle:has(#document_template)").click
    end
    click_on("Save")
  end

  # The rows of the problem table on the page: [where, field, problem, fix]
  def tc_problem_rows
    all("#template_check_problems tbody tr").map { |tr| tr.all("td").map { |td| td.text.squish } }
  end
end
World(TemplateCheckStepHelpers)

# ── Upload (H1, H2, E1–E8, X1–X3) ────────────────────────────────────────────────────────────────

When("I upload {string} as a new template {string} for the fund") do |file, name|
  tc_new_document(file, name)
end

When("I upload {string} as a new non-template document {string} for the fund") do |file, name|
  tc_new_document(file, name, template: false)
end

Then("the template {string} is not saved") do |name|
  expect(page).to have_css(".alert-danger", wait: 30)
  expect(Document.exists?(name:)).to be(false)
end

Then("the template {string} is saved") do |name|
  expect(page).to have_content("successfully", wait: 30)
  expect(Document.exists?(name:)).to be(true)
end

Then("the template check lists {int} problem(s)") do |count|
  expect(page).to have_css("#template_check_problems tbody tr", count:, wait: 30)
end

# Each row: the field (exact), the problem title and the fix (contained); "Stops generation" is part of the fix cell
Then("the template check lists these problems:") do |table|
  expect(page).to have_css("#template_check_problems tbody tr", count: table.hashes.size, wait: 30)
  rows = tc_problem_rows
  table.hashes.each_with_index do |expected, i|
    _number, where, field, problem, fix = rows[i]
    expect(field).to eq(expected["Field"]) if expected["Field"]
    expect(problem).to eq(expected["Problem"]) if expected["Problem"]
    expect(fix).to include(expected["Fix"]) if expected["Fix"]
    expect(where).to include(expected["Where"]) if expected["Where"]
  end
end

Then("the template check lists no problems") do
  expect(page).to have_no_css("#template_check_problems")
end

# A template as it was stored before the release: saved without the check, no stored result
Given("the fund has the template {string} made from {string}") do |name, file|
  @tc_document = Document.create!(entity: @fund.entity, name:, user: @user, owner: @fund, owner_tag: "Commitment Template",
                                  template: true, folder: @fund.document_folder, file: File.open(tc_file(file), "rb"),
                                  skip_template_check: true)
end

# The same, saved with the check (a clean file stores its result)
Given("the fund has the checked template {string} made from {string}") do |name, file|
  @tc_document = Document.create!(entity: @fund.entity, name:, user: @user, owner: @fund, owner_tag: "Commitment Template",
                                  template: true, folder: @fund.document_folder, file: File.open(tc_file(file), "rb"))
end

When("I replace the file of the template {string} with {string}") do |name, file|
  visit(edit_document_path(tc_template(name)))
  # A name of its own, so the upload wait cannot match the stored file's name already on the form
  replacement = tc_file(file).sub(/\.docx\z/, "-replacement.docx")
  FileUtils.cp(tc_file(file), replacement)
  tc_attach(replacement)
  click_on("Save")
end

When("I rename the template {string} to {string}") do |name, new_name|
  visit(edit_document_path(tc_template(name)))
  fill_in("document_name", with: new_name)
  click_on("Save")
  expect(page).to have_content("successfully", wait: 30)
end

Then("the template {string} still has the file {string}") do |name, file|
  expect(tc_template(name).reload.file.original_filename).to eq("#{file}.docx")
end

# ── Card and Check now (H2, H4, E30, X7) ─────────────────────────────────────────────────────────

When("I open the template {string}") do |name|
  visit(document_path(tc_template(name)))
end

When("I click Check now") do
  click_button("Check now")
end

Then("the template check card shows {string}") do |text|
  expect(page).to have_css("#document_template_check_card", text:, wait: 30)
end

Then("the page has no template check card") do
  expect(page).to have_no_css("#document_template_check_card")
end

Then("the template {string} has {int} stored check(s)") do |name, count|
  expect(TemplateCheck.where(document: tc_template(name)).count).to eq(count)
end

# X7 — Check now's job, run after the user lost the right to check the template (no screen: it is the
# job's own re-check of the policy)
When("Check now's job runs for the template {string} after my edit rights are removed") do |name|
  allow_any_instance_of(DocumentPolicy).to receive(:check_template?).and_return(false)
  TemplateCheckJob.perform_now(tc_template(name).id, @user.id)
end

# ── Backfill (E25, E26) - the operator's rake task, run as ops would ───────────────────────────────

When("ops runs the template check backfill for the entity") do
  @tc_backfill_output = StringIO.new
  TemplateCheckBackfill.call(entity_id: @fund.entity_id, execute: false, io: @tc_backfill_output)
end

When("ops runs the template check backfill for the entity with EXECUTE=1") do
  @tc_backfill_output = StringIO.new
  TemplateCheckBackfill.call(entity_id: @fund.entity_id, execute: true, io: @tc_backfill_output)
end

Then("the template check backfill reports {string}") do |text|
  expect(@tc_backfill_output.string).to include(text)
end

Then("no template check is stored") do
  expect(TemplateCheck.where(entity_id: @fund.entity_id).count).to eq(0)
end

# ── Drift guard (X4) - the merge engine itself, rendering each rule's fixture ──────────────────────

When("the merge engine renders the template file {string} for a non-individual investor") do |file|
  # The fields the rule fixtures and `clean` use (a commitment with no remittances)
  context = { "fund" => OpenStruct.new(name: "Alpha AIF I"), "date" => "08 December 2026",
              "investor_kyc" => OpenStruct.new(individual?: false, joint_holding: false, PAN: "AAAPL1234C"),
              "capital_commitment" => OpenStruct.new(investor_name: "Dorsey Family Office", committed_amount: "1,00,00,000"),
              "capital_remittances" => [] }
  output = File.join(tc_dir, "rendered_#{file}")
  @tc_render_error = nil
  begin
    Sablon.template(tc_file(file)).render_to_file("#{output}.docx", context)
    # Every shown text, field results included (a field the engine did not claim keeps its «…» text)
    @tc_render_text = Zip::File.open("#{output}.docx") do |zip|
      Nokogiri::XML(zip.read("word/document.xml")).xpath("//w:p", SablonFieldReader::NS)
              .map { |p| p.xpath(".//w:t", SablonFieldReader::NS).map(&:text).join }.join("\n")
    end
  rescue StandardError => e
    @tc_render_error = e
  end
end

Then("the rendered document contains {string}") do |text|
  expect(@tc_render_error).to be_nil
  expect(@tc_render_text).to include(text)
end

Then("the rendered document does not contain {string}") do |text|
  expect(@tc_render_error).to be_nil
  expect(@tc_render_text).not_to include(text)
end

# Rules 6, 8, 9 — the engine raises (SablonFieldErrorReporting wraps Sablon's own errors in a
# FieldEvaluationError naming the field)
Then("the merge engine refuses to render it") do
  expect(@tc_render_error).to be_present
end

# ── Security (X5, X6) - Check now by a view-only employee and by another firm ──────────────────────

Given("{string} is an employee of my firm who can only view the fund") do |name|
  @tc_users ||= {}
  user = FactoryBot.create(:user, entity: @entity, first_name: name)
  user.add_role(:employee)
  AccessRight.create!(entity: @entity, owner: @fund, user_id: user.id, notify: false, permissions: [:read])
  @tc_users[name] = user
end

When("{string} opens the template {string}") do |name, template_name|
  log_in(tc_user(name))
  visit(document_path(tc_template(template_name)))
end

# A request made outside the page (a crafted POST), in that user's own signed-in session
When("{string} posts Check now for the template {string} directly") do |name, template_name|
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.host! URI(Capybara.app_host.to_s).host if Capybara.app_host
  session.post("/users/sign_in", params: { user: { email: tc_user(name).email, password: "password" } })
  session.post(document_template_check_path(tc_template(template_name)))
  @tc_direct = session
end

Then("there is no Check now button") do
  expect(page).to have_css("#document_template_check_card", wait: 30)
  expect(page).to have_no_button("Check now")
end

Then("the direct request was refused") do
  # Refused requests never reach the job: no check is stored for any template
  expect(TemplateCheck.count).to eq(0)
  expect(@tc_direct.response.status).not_to eq(200)
end

# ── Generation (H5–H8, E27–E29, E31–E34, X8) - the doc-gen jobs, run as the Generate button runs them ─
# Commitments come from template_kyc_verification_steps.rb ("the fund has a commitment from … whose KYC is …"),
# and the run's messages are read with its "the generation reported …" helpers (tkv_run keeps @tkv_errors).

Given("the fund has {int} commitments with verified KYC") do |count|
  count.times { |i| steps %(Given the fund has a commitment from "Investor #{i + 1}" whose KYC is "verified") }
end

Given("{string}'s KYC has the custom field {string} set to {string}") do |name, field, value|
  kyc = tkv_commitment(name).investor_kyc
  kyc.update_column(:json_fields, (kyc.json_fields || {}).merge(field => value))
end

When("documents are generated for every commitment of the fund") do
  ActionMailer::Base.deliveries.clear
  tkv_run(CapitalCommitmentDocJob, @fund.id, nil, @user.id)
end

# E29 — a check stored for the file as it is now
Given("the template {string} has been checked") do |name|
  TemplateCheck.check_and_record!(tc_template(name), source: "check_now", user: @user)
end

# E29 — the file replaced through the model, as an import or the API would (the upload check runs and stores)
Given("the file of the template {string} is replaced with {string}") do |name, file|
  tc_template(name).update!(file: File.open(tc_file(file), "rb"))
end

Then("the generation reported {int} message(s) containing {string}") do |count, text|
  expect(@tkv_errors.count { |msg| msg.include?(text) }).to eq(count)
end

Then("the generation reported nothing about template checks") do
  expect(@tkv_errors.grep(/Template '|was not generated:/)).to be_empty
end

Then("the error email lists {string}") do |text|
  bodies = ActionMailer::Base.deliveries.map { |mail| (mail.html_part || mail).body.decoded }
  expect(bodies.join("\n")).to include(CGI.escapeHTML(text)).or include(text)
end

Then("{int} commitments have a document from {string}") do |count, template_name|
  expect(Document.not_templates.where(owner_tag: "Generated", from_template_id: tc_template(template_name).id).count).to eq(count)
end

Then("no commitment has a document from {string}") do |template_name|
  expect(Document.not_templates.where(owner_tag: "Generated", from_template_id: tc_template(template_name).id).count).to eq(0)
end

Then("the template {string} has a stored check from generation") do |name|
  expect(TemplateCheck.where(document: tc_template(name), source: "generation").count).to eq(1)
end

# E32 — the generated PDF's text
Then("{string}'s document from {string} contains {string}") do |name, template_name, text|
  expect(tc_generated_text(name, template_name)).to include(text)
end

Then("{string}'s document from {string} does not contain {string}") do |name, template_name, text|
  expect(tc_generated_text(name, template_name)).not_to include(text)
end

# E31 — a generator called on its own, outside a DocGenJob run (as the evergreen order screens do)
When("the commitment generator runs {string} for {string}'s commitment on its own") do |template_name, name|
  @tc_generator_error = nil
  begin
    CapitalCommitmentDocGenerator.new(tkv_commitment(name), tc_template(template_name), Time.zone.today, Time.zone.today, @user.id)
  rescue StandardError => e
    @tc_generator_error = e
  end
end

Then("the generator stopped with {string}") do |text|
  expect(@tc_generator_error).to be_a(TemplateCheck::Stopped)
  expect(@tc_generator_error.message).to include(text)
end

module TemplateCheckGenerationHelpers
  def tc_generated_text(name, template_name)
    document = tkv_generated(tkv_commitment(name), template_name).first
    expect(document).to be_present
    document.file.download { |file| PDF::Reader.new(file.path).pages.map(&:text).join("\n").squish }
  end
end
World(TemplateCheckGenerationHelpers)

# ── Review of PR 2005 ───────────────────────────────────────────────────────────────────────────

# X21 — a stored template the check cannot read is left to the engine: whatever the generator does, it is not
# a Template Check stop
Then("the generator did not stop for the template check") do
  expect(@tc_generator_error).not_to be_a(TemplateCheck::Stopped), "stopped with: #{@tc_generator_error&.message}"
end

# E65 — an earlier click's check is still waiting in the queue (the cache key is set; the test cache keeps
# nothing, so the key is stubbed for this template)
Given("a Check now of the template {string} is already queued") do |name|
  key = "template_check:#{tc_template(name).id}"
  allow(Rails.cache).to receive(:write).and_call_original
  allow(Rails.cache).to receive(:write).with(key, true, hash_including(unless_exist: true)).and_return(false)
  allow(Rails.cache).to receive(:exist?).and_call_original
  allow(Rails.cache).to receive(:exist?).with(key).and_return(true)
end
