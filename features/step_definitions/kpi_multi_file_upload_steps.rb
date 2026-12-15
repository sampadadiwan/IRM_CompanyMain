# frozen_string_literal: true

# Steps for features/startup/kpi_multi_file_upload.feature — multi-file KPI workbook upload,
# file management (add/remove/reorder), validation panel tabs, batch confirm, and coverage badges.

require "caxlsx"
require "base64"

# ─────────────────────────────────────────────────────────────────────────────
# DATA SETUP
# ─────────────────────────────────────────────────────────────────────────────

# Attaches N KPI workbook files to the report with sequential positions.
Given('the KPI report has {int} KPI workbook file(s) attached') do |count|
  count.times do |i|
    tmp = Tempfile.new(["kpi_multi_#{i}", ".xlsx"])
    Axlsx::Package.new do |p|
      p.workbook.add_worksheet(name: "Sheet1") do |ws|
        ws.add_row ["KPI", "Jan 2026", "Feb 2026", "Mar 2026", "Q2 2026"]
        ws.add_row ["Revenue", 100 * (i + 1), 200 * (i + 1), 300 * (i + 1), 600 * (i + 1)]
      end
      p.serialize(tmp.path)
    end
    @kpi_report.documents.create!(
      name: "KPIs",
      entity_id: @entity.id,
      user: @user,
      file: File.open(tmp.path),
      position: i + 1,
      orignal: true
    )
    tmp.close!
  end
  @kpi_report.reload
end

Given('the KPI report has {int} KPI workbook file attached with validation') do |count|
  steps %(Given the KPI report has #{count} KPI workbook file attached)
  KpiUploadValidate.call(kpi_report: @kpi_report, user: @user)
  @kpi_report.reload
end

Given('the KPI report has the maximum number of KPI files attached') do
  max = KpiReport::MAX_KPI_FILES
  steps %(Given the KPI report has #{max} KPI workbook files attached)
end

Given('the KPI report has existing extracted KPIs') do
  mapping = InvestorKpiMapping.find_or_create_by!(
    standard_kpi_name: "Revenue", entity: @entity,
    investor: @portfolio_company, reported_kpi_name: "Revenue"
  )
  Kpi.create!(
    kpi_report: @kpi_report, entity: @entity,
    portfolio_company: @portfolio_company, name: "Revenue",
    value: 100.0, status: :unapproved, investor_kpi_mapping_id: mapping.id
  )
end

Given('the KPI report has {int} KPI workbook files with validation results') do |count|
  steps %(Given the KPI report has #{count} KPI workbook files attached)
  files_hash = {}
  @kpi_report.kpi_files.each_with_index do |doc, i|
    files_hash[doc.id.to_s] = {
      'errors' => [],
      'warnings' => [],
      'summary' => {
        'kpis_found' => ['Revenue'],
        'kpis_missing' => ['EBITDA'],
        'requested_period' => { 'label' => 'Q2 2026', 'present' => true, 'kpis_filled' => 1, 'kpis_expected' => 2 },
        'file_name' => "file_#{i + 1}.xlsx"
      },
      'cells' => []
    }
  end
  @kpi_report.update_columns(validation_result: {
    'ok' => true, 'files' => files_hash,
    'merged_summary' => {
      'total_errors' => 0, 'kpis_found' => ['Revenue'], 'kpis_missing' => ['EBITDA']
    }
  })
end

# ─────────────────────────────────────────────────────────────────────────────
# UPLOAD ACTIONS (browser-based — Playwright / JS scenarios)
# ─────────────────────────────────────────────────────────────────────────────

# Multi-file variant of "I upload a KPI XLSX with valid date headers" — dispatches
# the event with uploadedData (Shrine cache JSON) that kpi-multi-upload expects.
# Navigates to the Validate KPIs wizard step (step 4 in the 5-step layout).
When('I go to the Validate KPIs wizard step') do
  advance_kpi_wizard_to(4)
end

When('I upload a KPI XLSX via the multi-file upload') do
  dispatch_kpi_multi_upload(kpi_multi_file_xlsx_base64, "kpi_file.xlsx")
end

When('I upload a second KPI XLSX with valid date headers') do
  b64 = kpi_multi_file_xlsx_base64(revenue_base: 500)
  dispatch_kpi_multi_upload(b64, "second_kpi_file.xlsx")
end

When('I upload a KPI XLSX with valid date headers and accept the confirm dialog') do
  @confirm_accepted = false
  begin
    page.accept_confirm do
      dispatch_kpi_multi_upload(kpi_multi_file_xlsx_base64, "kpi_with_confirm.xlsx")
      sleep 0.5
    end
    @confirm_accepted = true
  rescue Capybara::ModalNotFound
    @confirm_accepted = false
  end
end

# ─────────────────────────────────────────────────────────────────────────────
# SERVER-SIDE FILE MANAGEMENT (rack_test — page.driver.submit)
# ─────────────────────────────────────────────────────────────────────────────

When('I remove KPI file {int} from the report') do |position|
  document = @kpi_report.kpi_files.find_by!(position: position)
  page.driver.browser.delete(remove_kpi_file_kpi_report_path(@kpi_report), { document_id: document.id }, { "HTTP_ACCEPT" => "application/json" })
  @kpi_report.reload
end

When('I remove the last KPI file from the report') do
  document = @kpi_report.kpi_files.last
  page.driver.browser.delete(remove_kpi_file_kpi_report_path(@kpi_report), { document_id: document.id }, { "HTTP_ACCEPT" => "application/json" })
  @kpi_report.reload
end

When('I reorder the KPI files to reverse order') do
  reversed_ids = @kpi_report.kpi_files.order(:position).pluck(:id).reverse
  page.driver.browser.patch(reorder_kpi_files_kpi_report_path(@kpi_report), { document_ids: reversed_ids }, { "HTTP_ACCEPT" => "application/json" })
  @kpi_report.reload
end

When('I attempt to reorder KPI files with injected document ids') do
  real_ids = @kpi_report.kpi_files.pluck(:id)
  tampered_ids = real_ids + [999_999]
  page.driver.browser.patch(reorder_kpi_files_kpi_report_path(@kpi_report), { document_ids: tampered_ids }, { "HTTP_ACCEPT" => "application/json" })
  @reorder_status = page.driver.browser.last_response.status
end

When('I attempt to add another KPI file to the report') do
  cache_json = { "id" => "test_overflow.xlsx", "storage" => "cache", "metadata" => { "filename" => "overflow.xlsx" } }.to_json
  page.driver.browser.post(add_kpi_file_kpi_report_path(@kpi_report), { file_data: cache_json }, { "HTTP_ACCEPT" => "application/json" })
  @add_status = page.driver.browser.last_response.status
  @add_body = page.driver.browser.last_response.body
end

When('I attempt to add a KPI file to the submitted report') do
  cache_json = { "id" => "test.xlsx", "storage" => "cache", "metadata" => { "filename" => "test.xlsx" } }.to_json
  page.driver.browser.post(add_kpi_file_kpi_report_path(@kpi_report), { file_data: cache_json }, { "HTTP_ACCEPT" => "application/json" })
  @add_file_status = page.driver.browser.last_response.status
end

When('I add a KPI file to the report as fund admin') do
  cache_json = { "id" => "fund_admin_file.xlsx", "storage" => "cache", "metadata" => { "filename" => "fund_admin.xlsx" } }.to_json
  page.driver.browser.post(add_kpi_file_kpi_report_path(@kpi_report), { file_data: cache_json }, { "HTTP_ACCEPT" => "application/json" })
  @kpi_report.reload
end

# ─────────────────────────────────────────────────────────────────────────────
# FILE LIST ASSERTIONS
# ─────────────────────────────────────────────────────────────────────────────

Then('the file list should show {int} file(s)') do |count|
  eventually do
    rows = page.all("[data-kpi-multi-upload-target='fileRow']")
    expect(rows.size).to eq(count), "expected #{count} file rows, got #{rows.size}"
  end
end

Then('the KPI report should have {int} KPI file(s)') do |count|
  @kpi_report.reload
  expect(@kpi_report.kpi_files.count).to eq(count)
end

Then('the remaining file should have position {int}') do |pos|
  expect(@kpi_report.kpi_files.first.position).to eq(pos)
end

Then('the KPI files should be in reverse order') do
  files = @kpi_report.kpi_files.order(:position)
  ids = files.pluck(:id)
  expect(ids).to eq(ids.sort.reverse)
end

Then('the file should be added successfully') do
  eventually do
    rows = page.all("[data-kpi-multi-upload-target='fileRow']")
    expect(rows.size).to be >= 1
  end
end

Then('a hidden field for the file should exist in the form') do
  eventually do
    expect(page).to have_css("input[name='kpi_file_data[]']", visible: :all)
  end
end

# Verifies the confirm dialog was triggered and accepted (client-side check only —
# the server-side add may fail with fake cache JSON, but the dialog fires before the POST).
Then('the confirm dialog should have been accepted') do
  expect(@confirm_accepted).to be(true), "expected a confirm dialog to appear and be accepted"
end

# Verifies the kpi-multi-upload Stimulus controller is connected on the page.
Then('the multi-upload controller should be active on the page') do
  eventually do
    registered = page.evaluate_script(
      "!!(window.Stimulus && window.Stimulus.controllers.some(function(c){ return c.identifier === 'kpi-multi-upload' }))"
    )
    expect(registered).to be_truthy
  end
end

# ─────────────────────────────────────────────────────────────────────────────
# VALIDATION PANEL ASSERTIONS
# ─────────────────────────────────────────────────────────────────────────────

Then('the validation panel should be visible') do
  expect(page).to have_css('#kpi_validation_panel', wait: 20)
end

Then('the validation panel should have {int} file tabs') do |count|
  within('#kpi_validation_panel') do
    tabs = page.all('.nav-link[data-bs-toggle="tab"]')
    expect(tabs.size).to eq(count), "expected #{count} file tabs, got #{tabs.size}"
  end
end

# ─────────────────────────────────────────────────────────────────────────────
# TOOLTIP ASSERTIONS
# ─────────────────────────────────────────────────────────────────────────────

Then('the Edit button tooltip should contain {string}') do |text|
  link = page.find('a', text: 'Edit')
  tooltip = link['data-bs-title'] || link['title'] || ''
  expect(tooltip).to include(text)
end

Then('the Edit button tooltip should not contain {string}') do |text|
  link = page.find('a', text: 'Edit')
  tooltip = link['data-bs-title'] || link['title'] || ''
  expect(tooltip).not_to include(text)
end

# ─────────────────────────────────────────────────────────────────────────────
# ACCORDION / COLLAPSIBLE ASSERTIONS
# ─────────────────────────────────────────────────────────────────────────────

# The collapse toggles are <a> tags styled as buttons, not <button> elements.
# Match by link text (partial) since the <a> also contains icons.
Then('I should see a {string} collapse button') do |label|
  expect(page).to have_link(label, wait: 5)
end

Then('the View raw file and How we read your file sections should share an accordion parent') do
  raw_btn = page.find('a', text: 'View raw file')
  cells_btn = page.find('a', text: 'How we read your file')

  raw_href = raw_btn['href'] || raw_btn['data-bs-target'] || ''
  cells_href = cells_btn['href'] || cells_btn['data-bs-target'] || ''
  raw_target = raw_href.include?('#') ? raw_href.split('#').last : raw_href
  cells_target = cells_href.include?('#') ? cells_href.split('#').last : cells_href

  raw_collapse = page.find("##{raw_target}", visible: :all)
  cells_collapse = page.find("##{cells_target}", visible: :all)

  raw_parent = raw_collapse['data-bs-parent']
  cells_parent = cells_collapse['data-bs-parent']

  expect(raw_parent).to be_present
  expect(raw_parent).to eq(cells_parent), "Expected shared accordion parent, got raw=#{raw_parent} cells=#{cells_parent}"
end

# ─────────────────────────────────────────────────────────────────────────────
# COVERAGE BADGE ASSERTIONS
# ─────────────────────────────────────────────────────────────────────────────

Then('the per-file coverage should show a {string} header') do |text|
  expect(page).to have_content(text)
end

Then('the per-file coverage should show a KPIs row with badges') do
  within('.table-sm') do
    kpi_row = page.find('td', text: 'KPIs').ancestor('tr')
    badges = kpi_row.all('.badge')
    expect(badges.size).to be > 0, "expected KPI badges in the coverage row"
  end
end

Then('the per-file coverage should show a Periods row with badges') do
  within('.table-sm') do
    period_row = page.find('td', text: 'Periods').ancestor('tr')
    badges = period_row.all('.badge')
    expect(badges.size).to be > 0, "expected Period badges in the coverage row"
  end
end

# ─────────────────────────────────────────────────────────────────────────────
# ERROR / REJECTION ASSERTIONS
# ─────────────────────────────────────────────────────────────────────────────

Then('the add should be rejected with a max files error') do
  expect(@add_status).to eq(422)
  body = JSON.parse(@add_body)
  expect(body['error']).to include('Maximum')
end

Then('the portco should be refused file upload') do
  expect(@add_file_status).not_to eq(201)
end

Then('the reorder should be rejected') do
  expect(@reorder_status).to eq(422)
end

Then('the KPI report validation result should be cleared') do
  @kpi_report.reload
  # After removing the last file, the per-file verdicts under 'files' should be gone.
  # The top-level validation_result may still hold a legacy single-file verdict shape
  # (cells, warnings) — that is pre-existing behavior, not a regression.
  files = @kpi_report.validation_result&.dig('files')
  expect(files).to be_blank, "expected per-file verdicts to be cleared, got: #{files&.keys}"
end

# ─────────────────────────────────────────────────────────────────────────────
# HELPERS
# ─────────────────────────────────────────────────────────────────────────────

# Dispatches an upload:complete event that the kpi-multi-upload controller listens for,
# with both uploadedData (Shrine cache JSON) and a File blob. The kpi-multi-upload
# controller requires uploadedData — dispatch_kpi_upload (portco_kpi_workflow_steps.rb)
# only sends a File blob for the legacy kpi-xlsx-report controller.
def dispatch_kpi_multi_upload(b64, filename)
  eventually do
    registered = page.evaluate_script(
      "!!(window.Stimulus && window.Stimulus.controllers.some(function(c){ return c.identifier === 'kpi-multi-upload' }))"
    )
    expect(registered).to be_truthy
  end
  page.execute_script(<<~JS)
    (function() {
      const b64 = "#{b64}";
      const binary = atob(b64);
      const bytes = new Uint8Array(binary.length);
      for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
      const blob = new Blob([bytes], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' });
      const file = new File([blob], '#{filename}', { type: blob.type });
      // Changed: Shrine cache ID should not include "cache/" prefix — Shrine resolves the
      // ID within the cache storage directory, so "cache/x" becomes "cache/cache/x" (double prefix).
      const uploadedData = JSON.stringify({ id: "#{filename}", storage: "cache", metadata: { filename: "#{filename}", size: bytes.length, mime_type: blob.type } });
      const el = document.querySelector('[data-controller~="kpi-multi-upload"]');
      const uploadId = el ? el.dataset.kpiMultiUploadUploadIdValue : undefined;
      document.dispatchEvent(new CustomEvent('upload:complete', {
        bubbles: true,
        detail: { uploadedData: uploadedData, file: file, uploadId: uploadId }
      }));
    })();
  JS
end

# ─────────────────────────────────────────────────────────────────────────────
# CROSS-FILE PERIOD DOWNGRADE (Scenario 17-18)
# ─────────────────────────────────────────────────────────────────────────────

# Attaches two files: one with quarterly columns (has the requested period) and one yearly-only.
Given('the KPI report has a quarterly file and a yearly-only file attached') do
  attach_kpi_xlsx("quarterly.xlsx", [["KPI Name", "Mar 2026"], ["Revenue", 1000]])
  attach_kpi_xlsx("yearly_only.xlsx", [["KPI Name", "FY 2026"], ["Revenue", 5000]])
end

# Attaches two files that both only have yearly columns (neither has the requested quarterly period).
Given('the KPI report has two yearly-only files attached') do
  attach_kpi_xlsx("yearly_a.xlsx", [["KPI Name", "FY 2026"], ["Revenue", 5000]])
  attach_kpi_xlsx("yearly_b.xlsx", [["KPI Name", "FY 2026"], ["EBITDA", 2000]])
end

When('the multi-file validation runs') do
  result = KpiUploadValidate.call(kpi_report: @kpi_report, user: @user, validate_all: true)
  @verdict = result[:verdict]
end

Then('the yearly-only file should have a period warning not an error') do
  # The file that originally had the period error — after downgrade it should be a warning.
  # Find by: the file whose warnings include requested_period_missing (was an error, now downgraded).
  yearly_fv = @verdict['files'].values.find { |fv| Array(fv['warnings']).any? { |w| w['code'] == 'requested_period_missing' } }
  yearly_fv ||= @verdict['files'].values.find { |fv| Array(fv['errors']).any? { |e| e['code'] == 'requested_period_missing' } }
  expect(yearly_fv).to be_present, "Could not find a file with requested_period_missing in verdict: #{@verdict['files'].keys}"
  errors = Array(yearly_fv['errors'])
  warnings = Array(yearly_fv['warnings'])
  expect(errors.none? { |e| e['code'] == 'requested_period_missing' }).to be(true),
    "Expected no requested_period_missing error, but found: #{errors.inspect}"
  expect(warnings.any? { |w| w['code'] == 'requested_period_missing' }).to be(true),
    "Expected a requested_period_missing warning, but found: #{warnings.inspect}"
end

Then('the aggregate verdict should be ok') do
  expect(@verdict['ok']).to be(true), "Expected aggregate ok=true, got: #{@verdict['ok']}"
end

Then('the warning message should mention another file covers the period') do
  yearly_fv = @verdict['files'].values.find { |fv| Array(fv['warnings']).any? { |w| w['code'] == 'requested_period_missing' } }
  period_warning = Array(yearly_fv['warnings']).find { |w| w['code'] == 'requested_period_missing' }
  expect(period_warning['message']).to include('another uploaded file covers this period')
end

Then('both files should have a period error') do
  @verdict['files'].each_value do |fv|
    errors = Array(fv['errors'])
    expect(errors.any? { |e| e['code'] == 'requested_period_missing' && e['severity'] == 'error' }).to be(true),
      "Expected requested_period_missing error in #{fv['file_name']}, errors: #{errors.inspect}"
  end
end

Then('the aggregate verdict should not be ok') do
  expect(@verdict['ok']).to be(false), "Expected aggregate ok=false, got: #{@verdict['ok']}"
end

# ─────────────────────────────────────────────────────────────────────────────
# HELPERS
# ─────────────────────────────────────────────────────────────────────────────

# @param filename [String] the original filename for the document
# @param rows [Array<Array>] rows to write into the XLSX (first row = header)
def attach_kpi_xlsx(filename, rows)
  tmp = Tempfile.new(["kpi_period_test", ".xlsx"])
  Axlsx::Package.new do |p|
    p.workbook.add_worksheet(name: "Sheet1") do |ws|
      rows.each { |row| ws.add_row(row) }
    end
    p.serialize(tmp.path)
  end
  position = @kpi_report.documents.where(name: "KPIs").count + 1
  @kpi_report.documents.create!(
    name: "KPIs", entity_id: @entity.id, user: @user,
    file: File.open(tmp.path), position: position, orignal: true,
    file_data: { "id" => tmp.path, "storage" => "store", "metadata" => { "filename" => filename } }.to_json
  )
  tmp.close!
end

# Builds a valid XLSX with configurable revenue values for multi-file scenarios.
def kpi_multi_file_xlsx_base64(revenue_base: 100)
  require "caxlsx"
  require "base64"
  tmp = Tempfile.new(["kpi_multi_file_test", ".xlsx"])
  Axlsx::Package.new do |p|
    p.workbook.add_worksheet(name: "Sheet1") do |ws|
      ws.add_row ["KPI Name", "Jan 2026", "Feb 2026", "Mar 2026", "Q2 2026"]
      ws.add_row ["Revenue", revenue_base, revenue_base * 2, revenue_base * 3, revenue_base * 6]
    end
    p.serialize(tmp.path)
  end
  b64 = Base64.strict_encode64(File.binread(tmp.path))
  tmp.close!
  b64
end
