# Worked examples: openspec/changes/doc-gen-top-level-date-formatting/design.md#worked-examples
# The template is built per scenario from the portfolio report fixture, its body replaced by one
# "<field>: <value>" line per field, so each field's rendered text can be read back by name.

DATE_FIELDS_W_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze

def date_fields_template(fields)
  fields_template(fields.map { |field| fields_paragraph("#{field}: ", field) })
end

# The consolidated template for fields inside the loops: one line per company's fund line, "<company> <field>: <value>",
# then one per fund total, "<fund> <field>: <value>"
def loop_fields_template(line_fields, total_fields)
  fields_template(
    [loop_marker("portfolio_companies:each(c)"), loop_marker("c.funds:each(f)"),
     *line_fields.map { |field| fields_paragraph(" #{field}: ", field, label: "c.portfolio_company.investor_name") },
     loop_marker("c.funds:endEach"), loop_marker("portfolio_companies:endEach"),
     loop_marker("fund_totals:each(t)"),
     *total_fields.map { |field| fields_paragraph(" #{field}: ", field, label: "t.name") },
     loop_marker("fund_totals:endEach")]
  )
end

def merge_field_xml(instruction)
  %(<w:fldSimple w:instr=" MERGEFIELD #{instruction} \\* MERGEFORMAT "><w:r><w:t>«#{instruction}»</w:t></w:r></w:fldSimple>)
end

def fields_paragraph(text, field, label: nil)
  label_xml = label ? merge_field_xml("=#{label}") : ""
  %(<w:p xmlns:w="#{DATE_FIELDS_W_NS}">#{label_xml}<w:r><w:t xml:space="preserve">#{text}</w:t></w:r>#{merge_field_xml("=#{field}")}</w:p>)
end

def loop_marker(instruction)
  %(<w:p xmlns:w="#{DATE_FIELDS_W_NS}">#{merge_field_xml(instruction)}</w:p>)
end

def fields_template(paragraphs)
  base = Rails.root.join(REPORT_FIXTURES, "portfolio_report_template.docx").to_s
  path = Rails.root.join("tmp", "date_fields_#{SecureRandom.hex(6)}.docx").to_s
  (@date_field_files ||= []) << path
  FileUtils.cp(base, path)

  Zip::File.open(path) do |zip|
    doc = Nokogiri::XML(zip.read("word/document.xml"))
    body = doc.at_xpath("//w:body", "w" => DATE_FIELDS_W_NS)
    section = body.at_xpath("w:sectPr", "w" => DATE_FIELDS_W_NS)
    body.children.each { |node| node.remove unless node == section }
    paragraphs.each { |paragraph| section.add_previous_sibling(paragraph) }
    zip.get_output_stream("word/document.xml") { |out| out.write(doc.to_xml) }
  end
  path
end

After do
  @date_field_files&.each { |path| FileUtils.rm_f(path) }
end

def create_date_fields_report(template_name, fields)
  @date_report = PortfolioReport.create!(name: "Analyst Report", entity: @user.entity, tags: "TestTag")
  @date_report.document_folder
  @date_report.reload
  @date_template = Document.create!(name: template_name, entity: @date_report.entity, user_id: @user.id, owner: @date_report,
                                    owner_type: "PortfolioReport", file: File.open(date_fields_template(fields), "rb"),
                                    template: true, download: true, printing: true)
end

Given('a portfolio report with the template {string} showing:') do |template_name, table|
  @date_fields = table.hashes
  create_date_fields_report(template_name, @date_fields.pluck("field"))
end

Given('a portfolio report with the template {string} showing the field {string}') do |template_name, field|
  create_date_fields_report(template_name, [field])
end

# The dates are passed as text, as the generate form sends them
When('the report is run for {string} from {string} to {string} on {string}') do |company_names, start_date, end_date, run_on|
  ids = Investor.portfolio_companies.where(investor_name: company_names.split(",").map(&:strip)).pluck(:id)
  travel_to(Time.zone.parse("#{run_on} 12:00")) do
    capture_run_alerts
    PortfolioReportJob.perform_now(@date_report.id, @date_template.id, start_date, end_date, @user.id,
                                   portfolio_company_ids: ids, generate_missing_extracts: false)
  end
end

def report_lines(document)
  document.file.download { |file| return docx_text(file.path).split("\n") }
end

def company_report(template_name, company_name)
  documents = Document.where("name LIKE ?", "#{template_name} #{company_name} %")
  expect(documents.count).to eq(1), "expected one #{template_name} report for #{company_name}, found #{documents.count}"
  documents.first
end

Then('the {string} report for {string} shows each field as in the table') do |template_name, company_name|
  lines = report_lines(company_report(template_name, company_name))
  @date_fields.each do |row|
    expect(lines).to include("#{row['field']}: #{row['shows']}"),
                     "#{row['id']} #{row['field']}: expected #{row['shows'].inspect} in:\n#{lines.join("\n")}"
  end
end

Then('the {string} report for {string} shows {string}') do |template_name, company_name, line|
  expect(report_lines(company_report(template_name, company_name))).to include(line)
end

Then('the combined {string} document shows {string} {int} times') do |template_name, line, count|
  documents = Document.where("name LIKE ?", "#{template_name} % companies")
  expect(documents.count).to eq(1)
  expect(report_lines(documents.first).count(line)).to eq(count)
end

Given('a consolidated portfolio report with the template {string} showing the fields {string}') do |template_name, fields|
  create_consolidated_template(template_name, date_fields_template(fields.split(",").map(&:strip)))
end

Given('a consolidated portfolio report with the template {string} showing on each fund line {string} and on each total {string}') do |template_name, line_fields, total_fields|
  create_consolidated_template(template_name, loop_fields_template(line_fields.split(",").map(&:strip), total_fields.split(",").map(&:strip)))
end

def create_consolidated_template(template_name, path)
  report = PortfolioReport.create!(name: "Overview", entity: @user.entity, tags: "TestTag", consolidated: true)
  report.document_folder
  report.reload
  @date_template = Document.create!(name: template_name, entity: report.entity, user_id: @user.id, owner: report,
                                    owner_type: "PortfolioReport", file: File.open(path, "rb"),
                                    template: true, download: true, printing: true)
end

When('the consolidated pages are built for {string} from {string} to {string}') do |company_names, start_date, end_date|
  companies = Investor.portfolio_companies.where(investor_name: company_names.split(",").map(&:strip)).to_a
  @packet_run_dir = Rails.root.join("tmp/packet_test_#{SecureRandom.hex(4)}").to_s
  FileUtils.mkdir_p(@packet_run_dir)
  travel_to(Time.zone.parse("#{end_date} 12:00")) do
    path = PortfolioReportConsolidatedDocGenerator.new(companies, @date_template, start_date, end_date, @user.id,
                                                       output_dir: @packet_run_dir).call
    @consolidated_lines = docx_text(path).split("\n")
  end
end

Then('the consolidated pages show {string}') do |line|
  expect(@consolidated_lines).to include(line), "expected #{line.inspect} in:\n#{@consolidated_lines.join("\n")}"
end
