# frozen_string_literal: true

# Steps for features/startups/kpi_import_wide_row_sort.feature. Workbook building and the import itself
# come from kpi_upload_validation_steps.rb ("a KPI workbook with sheet", "the workbook is imported for
# the KPI report", "the KPI report has that workbook attached").

Given('another report of {string} has a stored check result of {int} KB') do |portco_name, kilobytes|
  portco = Investor.find_by!(investor_name: portco_name)
  report = KpiReport.create!(entity: @entity, portfolio_company: portco, user: @user,
                             as_of: Date.new(2025, 12, 31), period: "Month", tag_list: "Actual")
  verdict = { "ok" => true, "source" => "import", "document_id" => nil, "errors" => [], "warnings" => [],
              "summary" => { "cells_ok" => kilobytes }, "cells" => Array.new(kilobytes) { { "raw" => "x" * 1000 } } }
  report.update_columns(validation_result: verdict)
  expect(KpiReport.where(id: report.id).pick(:validation_result).to_json.bytesize).to be > kilobytes * 1000
end

Given("loading the portfolio company's reports fails with {string}") do |message|
  error = ActiveRecord::StatementInvalid.new("Mysql2::Error: #{message}, consider increasing server sort buffer size")
  allow_any_instance_of(KpiWorkbookReader).to receive(:existing_reports).and_raise(error)
end

# Records only what the workbook reader runs. The journey update after the import walks reports with
# find_each (ORDER BY id … LIMIT), but MySQL sorts only workflow_instances ids there and fetches each
# report by primary key, so whole report rows never enter a sort (EXPLAIN on MySQL, report: Blast Radius).
When('the workbook is imported for the KPI report, recording its SQL') do
  recorded = @recorded_sql = []
  recorder = ->(*, payload) { recorded << payload[:sql] unless payload[:name] == "SCHEMA" }
  allow_any_instance_of(KpiWorkbookReader).to receive(:extract_kpis).and_wrap_original do |original, *args|
    ActiveSupport::Notifications.subscribed(recorder, "sql.active_record") { original.call(*args) }
  end
  steps %(When the workbook is imported for the KPI report)
end

When('the attached workbook is checked') do
  KpiUploadValidate.call(kpi_report: @kpi_report.reload, user: @user)
  @kpi_report.reload
end

When('a new KPIs workbook is attached and checked') do
  path = build_kpi_test_workbook
  @kpi_report.documents.where(name: "KPIs").destroy_all
  @kpi_report.documents.build(entity_id: @entity.id, name: "KPIs", user_id: @user.id, file: File.open(path), owner: @kpi_report).save!
  KpiUploadValidate.call(kpi_report: @kpi_report.reload, user: @user)
  @kpi_report.reload
end

When('that workbook is checked without being saved') do
  path = build_kpi_test_workbook
  file = ActionDispatch::Http::UploadedFile.new(tempfile: File.open(path, "rb"), filename: File.basename(path))
  KpiUploadValidate.call(kpi_report: @kpi_report.reload, user: @user, file:)
  @kpi_report.reload
end

Then('{string} has {int} unapproved KPIs') do |portco_name, count|
  portco = Investor.find_by!(investor_name: portco_name)
  expect(Kpi.unapproved.where(portfolio_company_id: portco.id).count).to eq(count)
end

# A whole kpi_reports row carries validation_result; MySQL copies it into its sort buffer, so a sort of
# whole rows fails once one verdict outgrows the buffer (report: Root Cause).
Then('no SQL during the import sorted whole KPI report rows') do
  sorted = @recorded_sql.select { |sql| sql.match?(/SELECT\s+[`"]?kpi_reports[`"]?\.\*\s+FROM/i) && sql.match?(/ORDER BY/i) }
  expect(sorted).to be_empty, "Queries sorting whole kpi_reports rows:\n#{sorted.uniq.join("\n")}"
end

# Changed: multi-file verdicts store per-file results under 'files' keyed by document id,
# with no top-level 'document_id'. Check both shapes for backward compatibility.
Then('the stored check result came from the import of the attached workbook') do
  verdict = @kpi_report.reload.validation_result
  doc_id = @kpi_report.documents.find_by!(name: "KPIs").id
  expect(verdict["source"]).to eq("import")
  if verdict["files"].is_a?(Hash)
    expect(verdict["files"]).to have_key(doc_id.to_s)
  else
    expect(verdict["document_id"]).to eq(doc_id)
  end
end

# Changed: same multi-file shape handling for check/document source
Then('the stored check result came from a check of the attached workbook') do
  verdict = @kpi_report.reload.validation_result
  doc_id = @kpi_report.documents.find_by!(name: "KPIs").id
  expect(verdict["source"]).to eq("document")
  if verdict["files"].is_a?(Hash)
    expect(verdict["files"]).to have_key(doc_id.to_s)
  else
    expect(verdict["document_id"]).to eq(doc_id)
  end
end

# Changed: multi-file verdicts store errors inside each file's verdict under 'files',
# not at the top level. Collect errors from all files for the assertion.
Then('the stored check result has an error mentioning {string}') do |text|
  verdict = @kpi_report.reload.validation_result
  if verdict["files"].is_a?(Hash)
    messages = verdict["files"].values.flat_map { |fv| Array(fv["errors"]) }.pluck("message")
  else
    messages = Array(verdict["errors"]).pluck("message")
  end
  expect(messages).to include(a_string_including(text))
end

Then("the journey's import check fails with {string}") do |message|
  result = WorkflowChecks::KpiReport::Import.new.call(@kpi_report.reload)
  expect(result.passed).to be(false)
  expect(result.message).to eq(message)
end
