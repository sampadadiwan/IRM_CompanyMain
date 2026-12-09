# frozen_string_literal: true

# Steps for the bank template feature (distribution-payout-files, phase 3):
#   features/funds/payout_files/payout_bank_template.feature  F4 — upload, mapping, confirm, preview and the written file
#
# Built on PayoutFilesWorld (payout_file_steps.rb) and PayoutBatchesWorld (payout_batch_steps.rb). Templates are the
# fixtures in test/fixtures/payout_files. "Given" steps save formats through the model (as the page would have);
# "When" steps drive the real page — choosing the file, the header row and each column's filling.
module PayoutTemplatesWorld
  FIXTURES = Rails.root.join("test/fixtures/payout_files")

  # "Fill with" as a scenario names it → [source, format]; the routing field and the formats by their page labels
  def pt_source(label, detail)
    return ["routing", PayoutFileFormat::IFSC_SOURCE] if label == "IFSC/SWIFT box"
    return ["routing", "field:aba_routing_number"] if label == "ABA Routing Number"

    source, spec = PayoutSources::CATALOGUE.find { |_key, item| item[:label] == label } || raise("unknown filling #{label}")
    return [source, nil] if detail.blank? || source == "fixed"

    [source, spec.fetch(:formats).invert.fetch(detail)]
  end

  # A table of | column | fill with | value or format | → the stored column_mappings for that template
  def pt_mappings(file, header_row, rows)
    columns = File.open(FIXTURES.join(file)) do |io|
      TemplateColumnReader.call(io:, ext: File.extname(file).delete("."), header_row:)[:columns]
    end
    rows.map do |column, label, detail|
      index = columns.find { |item| item[:name] == column }&.dig(:index) || raise("no column #{column} in #{file}")
      source, format = pt_source(label, detail)
      { "column" => column, "index" => index, "source" => source, "value" => (detail if source == "fixed"), "format" => format }.compact
    end
  end

  # The template history: Meera saves it (and the confirmer, if any, confirms it); its alerts are not the scenario's
  def pt_save_template(fund_name, file, header_row, rows, maker: "Meera", confirmer: nil)
    format = pf_format(fund_name) || PayoutFileFormat.build_for(pf_fund(fund_name))
    format.assign_attributes(kind: "bank_template", header_row:, column_mappings: pt_mappings(file, header_row, rows))
    format.template = File.open(FIXTURES.join(file))
    format.save_change(by: pf_user(maker)) || raise("template not saved: #{format.errors.full_messages}")
    format.confirm!(by: pf_user(confirmer)) || raise("not confirmed") if confirmer

    ActionMailer::Base.deliveries.clear
    Noticed::Event.where(type: "PayoutFileNotifier").destroy_all
    format
  end

  # Waits until the page's column list has caught up with the last change (payout-format#refreshMapping)
  def pt_wait_idle
    expect(page).to have_no_css("#payout_file_format_form[data-refreshing]")
  end

  # The page's row for a bank column (its first cell is the column's name)
  def pt_row(column)
    within("#payout_mapping_rows") do
      find("tbody tr", text: column, match: :first) { |tr| tr.find("td", match: :first).text.strip == column }
    end
  end

  def pt_fill(column, label, detail = nil)
    pt_wait_idle
    row = pt_row(column)
    row_id = row[:id]
    option = label == "IFSC/SWIFT box" ? pf_ifsc_source_label : label
    row.find("select[id^='payout_mapping_source_']").find("option", exact_text: option).select_option
    pt_wait_idle
    return if detail.blank?

    within("##{row_id}") do
      if label == "Fixed value"
        field = find("input[id^='payout_mapping_value_']")
        field.fill_in(with: detail)
        field.send_keys(:tab)
      else
        find("select[id^='payout_mapping_format_']").find("option", exact_text: detail).select_option
      end
    end
    pt_wait_idle
  end

  # A file of exactly `bytes`: the ACH template with a stored padding part (still a readable xlsx)
  def pt_sized_xlsx(bytes)
    path = Rails.root.join("tmp", "payout_sized_#{ENV.fetch('TEST_ENV_NUMBER', '')}_#{bytes}.xlsx").to_s
    write = lambda do |pad|
      FileUtils.rm_f(path)
      Zip::File.open(FIXTURES.join("bulk_ach_upload.xlsx").to_s) do |source|
        Zip::File.open(path, create: true) do |zip|
          source.each { |entry| zip.get_output_stream(entry.name) { |out| out.write(entry.get_input_stream.read) } }
          zip.get_output_stream("customXml/pad.bin", compression_method: Zip::Entry::STORED) { |out| out.write("0" * pad) }
        end
      end
    end
    write.call(1000)
    write.call(1000 + bytes - File.size(path))
    raise "sized xlsx is #{File.size(path)} bytes, not #{bytes}" unless File.size(path) == bytes

    path
  end

  # X40 — an xlsx far under 2 MB that unpacks to `megabytes` (a zip bomb: zeros compress to almost nothing)
  def pt_unpacking_xlsx(megabytes)
    path = Rails.root.join("tmp", "payout_unpacks_#{ENV.fetch('TEST_ENV_NUMBER', '')}_#{megabytes}.xlsx").to_s
    FileUtils.rm_f(path)
    Zip::File.open(path, create: true) do |zip|
      zip.get_output_stream("xl/worksheets/sheet1.xml") { |out| out.write("0" * (megabytes * 1024 * 1024)) }
    end
    path
  end

  # The downloaded workbook's rows as text: amounts as the bank sees them (0.00), blanks as ""
  def pt_sheet_rows
    sheet = RubyXL::Parser.parse_buffer(@pb_download[:bytes])[0]
    sheet.sheet_data.rows.map do |row|
      Array(row&.cells).map do |cell|
        value = cell&.value
        value.is_a?(Numeric) ? format("%.2f", value) : value.to_s
      end
    end
  end
end
World(PayoutTemplatesWorld)

# ── setup ─────────────────────────────────────────────────────────────────────

Given("the fund {string} has the bank template {string} at header row {int} confirmed by {string}, mapped as:") do |fund_name, file, header_row, confirmer, table|
  pt_save_template(fund_name, file, header_row, table.raw, confirmer:)
end

Given("{string} saved the bank template {string} of {string}, mapped as:") do |maker, file, fund_name, table|
  pt_save_template(fund_name, file, 1, table.raw, maker:)
end

Given("the stored bank template of {string} is corrupted") do |fund_name|
  stored = pf_format(fund_name).template
  File.binwrite(stored.storage.path(stored.id), "not a spreadsheet")
  allow(ExceptionNotifier).to receive(:notify_exception).and_call_original
end

# ── on the page ───────────────────────────────────────────────────────────────

When("{string} chooses the bank template {string} on the payout format page of {string}") do |_first, file, fund_name|
  pf_open_format(fund_name)
  pf_set_check("payout_file_format_kind_bank_template", true)
  path = if file.match?(/\A\d+ bytes\z/) then pt_sized_xlsx(file.to_i)
         elsif (unpacked = file[/\Aan xlsx that unpacks to (\d+) MB\z/, 1]) then pt_unpacking_xlsx(unpacked.to_i)
         else PayoutTemplatesWorld::FIXTURES.join(file).to_s
         end
  attach_file("payout_file_format_template", path)
  pt_wait_idle
end

When("{string} sets the header row to {int}") do |_first, number|
  field = find("#payout_file_format_header_row")
  field.fill_in(with: number.to_s)
  field.send_keys(:tab)
  pt_wait_idle
end

When("{string} fills the column {string} with {string}") do |_first, column, label|
  pt_fill(column, label)
end

When("{string} fills the column {string} with {string} as {string}") do |_first, column, label, detail|
  pt_fill(column, label, detail)
end

When("{string} fills the template columns:") do |_first, table|
  table.raw.each { |column, label, detail| pt_fill(column, label, detail) }
end

Then("the template columns are:") do |table|
  pt_wait_idle
  names = within("#payout_mapping_rows") { all("tbody tr").map { |tr| tr.find("td", match: :first).text.strip } }
  expect(names).to eq(table.raw.flatten)
end

Then("the example row is for {string}") do |name|
  expect(page).to have_css("#payout_mapping_rows thead", text: "Example (#{name})")
end

Then("the example row shows {string} under {string}") do |value, column|
  pt_wait_idle
  expect(pt_row(column).find("td[id^='payout_mapping_example_']").text.strip).to eq(value)
end

Then("the template summary says {string}") do |text|
  expect(page).to have_css("#payout_template_summary", text:)
end

Then("the template note says {string}") do |text|
  expect(page).to have_css("#payout_preamble_note", text:)
end

Then("the template error says {string}") do |text|
  pt_wait_idle
  expect(page).to have_css("#payout_template_error", text:)
  expect(page).to have_no_css("#payout_mapping_rows")
end

# ── crafted requests ─────────────────────────────────────────────────────────

# The stored mapping, with one column's filling replaced — what the page never sends
When("{string} sends the bank template mapping of {string} directly with {string} filled with {string} {string}") do |first, fund_name, column, source, value|
  mappings = pf_format(fund_name).column_mappings.map do |mapping|
    mapping["column"] == column ? mapping.merge("source" => source, "value" => value) : mapping
  end
  @pf_direct = pf_direct_session(first)
  @pf_direct.patch(fund_payout_file_format_path(pf_fund(fund_name)),
                   params: { payout_file_format: { kind: "bank_template", header_row: 1, column_mappings: mappings.each_with_index.to_h { |m, i| [i.to_s, m] } } })
end

# X39 — a new template sent with the fillings made for the stored one (what a Save before the columns were re-read
# would send): multipart, in Meera's own session
When("{string} sends the bank template {string} for {string} directly with the stored fillings") do |first, file, fund_name|
  mappings = pf_format(fund_name).column_mappings
  upload = Rack::Test::UploadedFile.new(PayoutTemplatesWorld::FIXTURES.join(file).to_s, "text/csv", original_filename: file)
  @pf_direct = pf_direct_session(first)
  @pf_direct.patch(fund_payout_file_format_path(pf_fund(fund_name)),
                   params: { payout_file_format: { kind: "bank_template", header_row: 1, template: upload,
                                                   column_mappings: mappings.each_with_index.to_h { |m, i| [i.to_s, m] } } })
end

Then("the stored payout format of {string} still uses the template {string}") do |fund_name, file|
  expect(pf_format(fund_name).reload.template.original_filename).to eq(file)
end

Then("the stored payout format of {string} still fills {string} with {string}") do |fund_name, column, source|
  expect(pf_format(fund_name).reload.column_mappings.find { |mapping| mapping["column"] == column }["source"]).to eq(source)
end

# ── the written file ─────────────────────────────────────────────────────────

Then("row {int} of the downloaded sheet is:") do |number, table|
  expect(pt_sheet_rows[number - 1]).to eq(table.raw.first.map { |cell| pb_text(cell) })
end

Then("the downloaded sheet has {int} rows") do |count|
  expect(pt_sheet_rows.size).to eq(count)
end

Then("rows {int} to {int} of the downloaded sheet equal the template {string}") do |from, to, file|
  template = RubyXL::Parser.parse(PayoutTemplatesWorld::FIXTURES.join(file).to_s)[0]
  expected = (from..to).map { |number| Array(template[number - 1]&.cells).map { |cell| cell&.value.to_s } }
  expect(pt_sheet_rows[(from - 1)..(to - 1)]).to eq(expected)
end

Then("row {int} of the downloaded sheet is bold") do |number|
  row = RubyXL::Parser.parse_buffer(@pb_download[:bytes])[0][number - 1]
  # (Capybara's own `all` shadows RSpec's matcher inside steps)
  expect(row.cells.compact.map(&:is_bolded).uniq).to eq([true])
end

Then("the downloaded amount cells are numbers shown as {string}") do |code|
  sheet = RubyXL::Parser.parse_buffer(@pb_download[:bytes])[0]
  amount_index = sheet[0].cells.index { |cell| cell&.value == "Amount" }
  cells = sheet.sheet_data.rows.drop(1).pluck(amount_index)
  expect(cells.map { |cell| [cell.value.class < Numeric, cell.number_format&.format_code] }.uniq).to eq([[true, code]])
end

Then("line {int} of the downloaded file is {string}") do |number, text|
  expect(@pb_download[:bytes].force_encoding("UTF-8").lines(chomp: true)[number - 1]).to eq(pb_text(text))
end

Then("line {int} of the downloaded file equals line {int} of the template {string}") do |number, template_line, file|
  expect(@pb_download[:bytes].force_encoding("UTF-8").lines(chomp: true)[number - 1]).to eq(PayoutTemplatesWorld::FIXTURES.join(file).read.lines(chomp: true)[template_line - 1])
end

Then("cell {string} of the downloaded sheet is the text {string}, not a formula") do |ref, text|
  row, column = RubyXL::Reference.ref2ind(ref)
  cell = RubyXL::Parser.parse_buffer(@pb_download[:bytes])[0][row][column]
  expect([cell.value, cell.formula]).to eq([text, nil])
end

# E91 — the template's first records byte for byte, then the payment lines, each ending in CRLF
Then("the downloaded file is the first {int} CSV records of the template {string}, then the CRLF lines:") do |count, file, table|
  template = PayoutTemplatesWorld::FIXTURES.join(file).binread
  kept = +""
  csv = CSV.new(template, row_sep: "\r\n")
  count.times { csv.shift && (kept << csv.line) }
  expected = kept + table.raw.map { |row| "#{pb_text(row.first)}\r\n" }.join
  expect(@pb_download[:bytes].b).to eq(expected.b)
end

Then("batch {int} of {string} recorded the bank code {string} for {string}") do |number, title, code, name|
  expect(pb_batch(number, title).payout_batch_items.find_by!(investor_name: name).routing_number).to eq(code)
end

# E59 — the writer alone: an INR fund's amount is written as a plain number
When("the bank template writer writes a net payable of {string} for the fund {string}") do |amount, fund_name|
  format = PayoutFileFormat.new(kind: "bank_template", header_row: 1,
                                column_mappings: [{ "column" => "Account", "index" => 0, "source" => "account_number" },
                                                  { "column" => "Amount", "index" => 1, "source" => "net_payable" }])
  format.template = File.open(PayoutTemplatesWorld::FIXTURES.join("two_names.csv"))
  row = PayoutEligibility::ReadyRow.new(account: "12884421", amount_cents: (BigDecimal(amount.delete(",")) * 100).to_i)
  distribution = CapitalDistribution.new(fund: pf_fund(fund_name), title: "Q3 2026 Income")
  @pb_download = BankTemplateWriter.new.write(rows: [row], format:, effective_date: Date.current, batch_number: 1, distribution:)
                                   .then { |out| { name: out[:file_name], bytes: out[:bytes] } }
end
