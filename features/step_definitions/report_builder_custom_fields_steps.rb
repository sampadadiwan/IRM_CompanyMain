# frozen_string_literal: true

# Report Builder: custom fields as columns — shared setup and checks.
# Builds on the Acme report builder data (report_builder_trust_steps.rb).
# Worked examples: openspec/changes/report-builder-custom-fields/design.md#worked-examples

module ReportBuilderCustomFieldsWorld
  # The firm's form for a table: the default one, or a second one with its own tag (E1)
  def rbcf_form_type(entity, model, tag: "Default")
    FormType.find_or_create_by!(entity: entity, name: model, tag: tag)
  end

  def rbcf_add_fields(form_type, table)
    table.hashes.each do |row|
      form_type.form_custom_fields.create!(name: row["name"], label: row["label"], field_type: row["field_type"],
                                           meta_data: row["meta_data"].presence)
    end
  end

  # Custom values are written straight to json_fields, so no form callback recalculates them
  def rbcf_set_values(record, field, value)
    record.update_columns(json_fields: (record.json_fields || {}).merge(field => value))
  end

  def rbcf_kyc(name)
    InvestorKyc.find_by!(entity_id: @entity.id, full_name: name)
  end

  def rbcf_commitment(folio)
    CapitalCommitment.find_by!(entity_id: @entity.id, folio_id: folio)
  end

  # Rows of the Guided setup Columns step's "Available on …" list: { label => custom? }
  def rbcf_wizard_list
    page_doc.css(".wizard-panel-card").first.css(".wizard-row-card").to_h do |card|
      [card.at_css(".text-truncate").text.strip, card.css(".badge").any? { |b| b.text.strip == "Custom" }]
    end
  end

  # The builder picker's label element for a column of the row's own source
  def rbcf_builder_label(label)
    page_doc.css(".rb-column-groups details").first.css(".form-check-label").find do |el|
      el.children.select(&:text?).map(&:text).join.strip == label
    end
  end

  def rbcf_signed_in_session(user)
    @rb_session = nil
    rb_sign_in(user)
  end

  def rbcf_export_sheet(report, rows)
    columns = report.grid_view_preferences.reorder(:sequence, :id).to_a
    binary = ReportBuilderXlsxExporter.new(report: report, rows: rows, columns: columns).generate
    file = Tempfile.new(["rbcf_export", ".xlsx"], binmode: true)
    file.write(binary)
    file.rewind
    Roo::Spreadsheet.open(file.path).sheet(0)
  end
end

World(ReportBuilderCustomFieldsWorld)

# ─────────────────────────────────────────────────────────────────────────────
# Setup
# ─────────────────────────────────────────────────────────────────────────────

Given("Acme's {string} form has the custom fields:") do |model, table|
  rbcf_add_fields(rbcf_form_type(@entity, model), table)
end

Given("Acme's {string} form tagged {string} has the custom fields:") do |model, tag, table|
  rbcf_add_fields(rbcf_form_type(@entity, model, tag: tag), table)
end

Given("Acme has a KYC {string} for {string}") do |name, investor_name|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: investor_name)
  FactoryBot.create(:investor_kyc, entity: @entity, investor: investor, full_name: name)
end

Given("the KYCs have the custom values:") do |table|
  table.hashes.each { |row| rbcf_set_values(rbcf_kyc(row["kyc"]), row["field"], row["value"]) }
end

Given("the commitments have the custom values:") do |table|
  table.hashes.each { |row| rbcf_set_values(rbcf_commitment(row["folio"]), row["field"], row["value"]) }
end

Given("Acme deletes the custom field {string} from its {string} form") do |name, model|
  FormCustomField.joins(:form_type).find_by!(form_types: { entity_id: @entity.id, name: model }, name: name).destroy!
end

Given("another firm {string} with an admin {string} has a {string} form with the custom field {string}") do |firm, admin, model, label|
  @other_entity = build_fund_entity(name: firm)
  @other_user = FactoryBot.create(:user, entity: @other_entity, first_name: admin, permissions: User.permissions.keys)
  @other_user.add_role(:company_admin)
  rbcf_form_type(@other_entity, model).form_custom_fields.create!(name: label.parameterize(separator: "_"),
                                                                  label: label, field_type: "TextField")
end

# ─────────────────────────────────────────────────────────────────────────────
# Pickers
# ─────────────────────────────────────────────────────────────────────────────

When("I open the Guided setup Columns step") do
  rb_session.get "/report_builder/#{@report.id}/wizard/columns"
  @last_rb_response = rb_session.response
  expect(@last_rb_response.status).to eq(200), "status #{@last_rb_response.status}"
end

When("{string} opens the Guided setup Columns step of a {string} report of their firm") do |_admin, root_model|
  @report = build_report(entity: @other_entity, user: @other_user, root_model: root_model, columns: [])
  rbcf_signed_in_session(@other_user)
  step "I open the Guided setup Columns step"
end

Then("the Guided setup list shows {string} as custom") do |label|
  list = rbcf_wizard_list
  expect(list).to have_key(label), "#{label} not in #{list.keys.inspect}"
  expect(list[label]).to be(true), "#{label} has no Custom tag"
end

Then("the Guided setup list shows {string} without a custom tag") do |label|
  expect(rbcf_wizard_list[label]).to be(false)
end

Then("the Guided setup list does not show {string}") do |label|
  expect(rbcf_wizard_list.keys).not_to include(label)
end

Then("the Guided setup list shows {string} once") do |label|
  expect(rbcf_wizard_list.keys.count(label)).to eq(1)
end

Then("the builder picker lists {string} under {string} as custom") do |label, group|
  el = rbcf_builder_label(label)
  expect(el).not_to be_nil, "#{label} not in the builder picker"
  expect(el.css(".badge").map { |b| b.text.strip }).to include("Custom")
  heading = el.ancestors(".form-check").first.xpath("preceding-sibling::div[contains(@class,'text-muted')][1]").text.strip
  expect(heading).to eq(group)
end

# ─────────────────────────────────────────────────────────────────────────────
# Values, sort, totals, export
# ─────────────────────────────────────────────────────────────────────────────

Then("the report page shows {string} in the row of {string}") do |value, row_text|
  rb_session.get "/report_builder/#{@report.id}/view"
  @last_rb_response = rb_session.response
  row = page_doc.css("table tbody tr").find { |tr| tr.text.include?(row_text) }
  expect(row).not_to be_nil, "no row with #{row_text}"
  expect(row.text).to include(value)
end

Then("the export shows {string} under {string} in the row of {string}") do |value, header, row_text|
  sheet = rbcf_export_sheet(@report.reload, @rows)
  header_row = sheet.row(3)
  col = header_row.index(header)
  expect(col).not_to be_nil, "no #{header} header in #{header_row.inspect}"
  row = (4..sheet.last_row).map { |i| sheet.row(i) }.find { |r| r.compact.map(&:to_s).include?(row_text) }
  expect(row).not_to be_nil, "no export row with #{row_text}"
  expect(row[col].to_s).to eq(value)
end

Then("the export cell under {string} in the row of {string} is a date") do |header, row_text|
  sheet = rbcf_export_sheet(@report.reload, @rows)
  col = sheet.row(3).index(header)
  row = (4..sheet.last_row).map { |i| sheet.row(i) }.find { |r| r.compact.map(&:to_s).include?(row_text) }
  expect(row[col]).to be_a(Date)
end

Then("the rows in order by {string} are {string}") do |column, names|
  expect(@rows.map { |r| r[column].to_s }).to eq(names.split(",").map(&:strip))
end

Then("the totals row has {string} for {string}") do |expected, key|
  config = ReportBuilderConfig.new(@report.reload.template, entity: @report.entity)
  totals = ReportBuilderTotals.new(rows: @rows, columns: @engine.columns, config: config).call
  gvp_key = @engine.columns.find { |c| c.key.split(";").first.strip == key }.key
  expect(totals[gvp_key].to_d).to eq(BigDecimal(expected))
end

Then("the report check has no warning about {string}") do |label|
  expect(health_items.select { |i| i[:level] == :warning }.pluck(:message).grep(/#{Regexp.escape(label)}/)).to be_empty
end

# ─────────────────────────────────────────────────────────────────────────────
# Related data (one per row) and the query budget
# ─────────────────────────────────────────────────────────────────────────────

When("I open the Guided setup Summarize step") do
  rb_session.get "/report_builder/#{@report.id}/wizard/aggregates"
  @last_rb_response = rb_session.response
  expect(@last_rb_response.status).to eq(200), "status #{@last_rb_response.status}"
end

# The Summarize step's "Add a column" list for one related data: { label => custom? }
def rbcf_summarize_list(relation)
  card = page_doc.css(".wizard-panel-card").find { |c| c.at_css("h6")&.text&.strip == relation.humanize }
  expect(card).not_to be_nil, "no Summarize card for #{relation}"
  card.css(".col-md-5 .wizard-row-card").to_h do |row|
    [row.at_css(".text-truncate").text.strip, row.css(".badge").any? { |b| b.text.strip == "Custom" }]
  end
end

Then("the Summarize step lists {string} as custom for {string}") do |label, relation|
  expect(rbcf_summarize_list(relation)[label]).to be(true), "#{label} not listed as custom for #{relation}"
end

Then("the Summarize step does not list {string} for {string}") do |label, relation|
  expect(rbcf_summarize_list(relation).keys).not_to include(label)
end

Given("Acme has {int} more KYCs for {string}") do |count, investor_name|
  investor = Investor.find_by!(entity_id: @entity.id, investor_name: investor_name)
  count.times { |i| FactoryBot.create(:investor_kyc, entity: @entity, investor: investor, full_name: "Extra KYC #{i + 1}") }
end

# Counts the SQL a report page visit runs (schema and cached queries excluded)
def rbcf_report_page_queries
  count = 0
  counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
    rb_session.get "/report_builder/#{@report.id}/view"
  end
  expect(rb_session.response.status).to eq(200)
  count
end

When("I note the queries the report page runs") do
  @rbcf_queries = rbcf_report_page_queries
end

Then("opening the report page again runs the same number of queries, at most {int}") do |budget|
  again = rbcf_report_page_queries
  expect(again).to eq(@rbcf_queries), "#{@rbcf_queries} queries before, #{again} after more rows"
  expect(again).to be <= budget, "#{again} queries, budget #{budget}"
end

# ─────────────────────────────────────────────────────────────────────────────
# AI draft (fake AI from report_builder_assistant_steps.rb)
# ─────────────────────────────────────────────────────────────────────────────

Given("the AI's answer joins {string}") do |relation|
  @ai_answer["spec"]["joins"] = [{ "relation" => relation }]
end

Then("the draft has no column {string}") do |key|
  expect(@draft.reload.grid_view_preferences.pluck(:key)).not_to include(key)
end

Then("the prompts sent to the AI include {string}") do |text|
  expect(ai_prompts.join("\n")).to include(text)
end

Then("the prompts sent to the AI contain none of the values {string}") do |values|
  sent = ai_prompts.join("\n")
  values.split(",").map(&:strip).each do |value|
    expect(sent).not_to match(/\b#{Regexp.escape(value)}\b/), "the prompt contains the value #{value}"
  end
end

Then("the prompt lists {string} under the related data {string}") do |key, line_start|
  line = ai_prompts.join("\n").lines.find { |l| l.start_with?(line_start) }
  expect(line).not_to be_nil, "no related data line #{line_start}"
  expect(line.split(":", 2).last.split(",").map(&:strip)).to include(key)
end

Then("the draft shows {string} as a column of the report's own rows") do |label|
  badge = draft_doc.css(".rb-wizard-summary .badge.bg-primary-subtle").find { |b| b.text.strip == label }
  expect(badge).not_to be_nil, "#{label} isn't shown as an own column"
  expect(badge["title"]).to end_with("'s #{label.downcase}")
end

# ─────────────────────────────────────────────────────────────────────────────
# Searching Guided setup's column lists (browser — the search runs in Stimulus)
# ─────────────────────────────────────────────────────────────────────────────

When("I open the Guided setup {string} step in the browser") do |step_name|
  unless @rbcf_browser_signed_in
    visit("/users/sign_in")
    fill_in("user_email", with: @user.email)
    fill_in("user_password", with: "password")
    click_on("Log In")
    expect(page).not_to have_current_path("/users/sign_in", wait: 15)
    @rbcf_browser_signed_in = true
  end
  visit("/report_builder/#{@report.id}/wizard/#{step_name}")
end

When("I search the columns for {string}") do |query|
  find("input[aria-label^='Search'][data-action*='report-builder-select#filter']").fill_in(with: query)
end

# The visible rows of the list(s) you add from: Columns step's left list, Summarize's "Add a column"
def rbcf_visible_add_rows
  rows = page.all("[data-report-builder-select-target='row']", visible: true)
  rows.map { |r| r.find(".text-truncate").text.strip }
end

Then("the columns I can add are {string}") do |labels|
  expected = labels.split(",").map(&:strip).sort
  expect(page).to have_css("[data-report-builder-select-target='row']", visible: true, count: expected.size, wait: 10)
  expect(rbcf_visible_add_rows.sort).to eq(expected)
end

When("I add {string} from the list") do |label|
  row = page.all("[data-report-builder-select-target='row']", visible: true).find { |r| r.find(".text-truncate").text.strip == label }
  expect(row).not_to be_nil, "#{label} is not in the list"
  row.find("form button").click
end

Then("{string} is among my columns") do |label|
  expect(page).to have_css(".wizard-label-input[value='#{label}']", wait: 15)
end

Then("the search box still says {string}") do |query|
  expect(find("input[aria-label^='Search'][data-action*='report-builder-select#filter']").value).to eq(query)
end

# ─────────────────────────────────────────────────────────────────────────────
# KYC form types, merged fields, form hints (E17–E26)
# ─────────────────────────────────────────────────────────────────────────────

Then("the Guided setup list shows {string} with the hint {string}") do |label, hint|
  card = page_doc.css(".wizard-panel-card").first.css(".wizard-row-card").find { |c| c.at_css(".text-truncate").text.strip == label }
  expect(card).not_to be_nil, "#{label} not listed"
  expect(card.at_css(".text-muted.small")&.text&.strip).to eq("· #{hint}")
end

Then("the Custom tag of {string} says {string}") do |label, text|
  card = page_doc.css(".wizard-panel-card").first.css(".wizard-row-card").find { |c| c.at_css(".text-truncate").text.strip == label }
  badge = card.css(".badge").find { |b| b.text.strip == "Custom" }
  expect(badge["title"]).to include(text)
end

Then("{string} shows the form hint {string}") do |label, hint|
  row = page.all("[data-report-builder-select-target='row']", visible: true).find { |r| r.find(".text-truncate").text.strip == label }
  expect(row).to have_css(".text-muted.small", text: "· #{hint}")
end

Given("the KYC {string} has the list {string} in {string}") do |kyc, values, field|
  rbcf_set_values(rbcf_kyc(kyc), field, values.split(",").map(&:strip))
end

Then("the export headers include {string} and not {string}") do |header, not_header|
  headers = rbcf_export_sheet(@report.reload, @rows).row(3).map(&:to_s)
  expect(headers).to include(header)
  expect(headers).not_to include(not_header)
end

Then("the {string} columns are listed in the same order for a firm without custom fields") do |model|
  klass = model.constantize
  empty_firm = ReportBuilderCustomFields.new(build_fund_entity(name: "No Custom Fields Capital"))
  expect(ReportBuilderColumnCatalog.columns_for(klass, custom_fields: empty_firm)).to eq(ReportBuilderColumnCatalog.columns_for(klass))
end
