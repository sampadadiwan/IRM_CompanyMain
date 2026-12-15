# Worked examples: openspec/changes/doc-gen-top-level-date-formatting/design.md#worked-examples
# Templates are built with date_fields_template (portfolio_report_date_formatting_steps.rb): one
# "<field>: <value>" line per field. Each document is generated on 2026-09-30, and the records with a
# single business date (commitment, payment, remittance) are dated 2026-09-30 first.

DOC_GEN_DATES_RUN_ON = "2026-09-30 12:00".freeze
DOC_GEN_RECORD_DATE = Date.new(2026, 9, 30)

Given('the fund has a template {string} showing the fields {string}') do |name, fields|
  @fund ||= Fund.last
  @date_template_path = date_fields_template(fields.split(",").map(&:strip))
  @date_template = Document.create!(name:, owner_tag: "Template", template: true, owner: @fund, entity_id: @fund.entity_id,
                                    user: @user, file: File.open(@date_template_path, "rb"))
end

def generate_with_dates
  travel_to(Time.zone.parse(DOC_GEN_DATES_RUN_ON)) { yield @date_template.reload }
  @generated_date_doc = Document.where(from_template_id: @date_template.id).order(:id).last
  expect(@generated_date_doc).to be_present, "no document was generated from #{@date_template.name}"
end

When('the commitment document is generated from the template {string}') do |_name|
  commitment = CapitalCommitment.last
  commitment.update!(investor_kyc: InvestorKyc.last) if commitment.investor_kyc.blank?
  commitment.update_column(:commitment_date, DOC_GEN_RECORD_DATE)
  generate_with_dates { |template| CapitalCommitmentDocGenerator.new(commitment.reload, template, Time.zone.now, Time.zone.now, @user.id) }
end

Given('the first commitment was created on {string}') do |date|
  CapitalCommitment.last.update_column(:created_at, Time.zone.parse("#{date} 10:00"))
end

When('the commitment document is generated from the template {string} with no commitment date') do |_name|
  commitment = CapitalCommitment.last
  commitment.update!(investor_kyc: InvestorKyc.last) if commitment.investor_kyc.blank?
  commitment.update_column(:commitment_date, nil)
  generate_with_dates { |template| CapitalCommitmentDocGenerator.new(commitment.reload, template, Time.zone.now, Time.zone.now, @user.id) }
end

When('the distribution notice is generated from the template {string}') do |_name|
  payment = CapitalDistributionPayment.order(:id).first
  link_kyc_to(payment)
  payment.update_column(:payment_date, DOC_GEN_RECORD_DATE)
  generate_with_dates { |template| CapitalDistributionPaymentDocGenerator.new(payment.reload, template, nil, nil, @user.id) }
end

When('the call notice is generated from the template {string}') do |_name|
  remittance = CapitalRemittance.order(:id).first
  link_kyc_to(remittance)
  remittance.update_column(:remittance_date, DOC_GEN_RECORD_DATE)
  generate_with_dates { |template| CapitalRemittanceDocGenerator.new(remittance.reload, template, nil, nil, @user.id) }
end

# The dates are passed as text, as the generate forms send them
When('the investor statement is generated from the template {string} for {string} to {string}') do |_name, start_date, end_date|
  commitment = CapitalCommitment.last
  commitment.update!(investor_kyc: InvestorKyc.last) if commitment.investor_kyc.blank?
  generate_with_dates { |template| SoaGenerator.new(commitment.reload, template, start_date, end_date, @user.id) }
end

When('the KYC document is generated from the template {string} for {string} to {string}') do |_name, start_date, end_date|
  generate_with_dates { |template| KycDocGenerator.new(InvestorKyc.last, template, start_date, end_date, @user.id) }
end

When('the fund document is generated from the template {string} for {string} to {string}') do |_name, start_date, end_date|
  generate_with_dates { |template| FundDocGenerator.new(@fund, template, start_date, end_date, @user.id) }
end

When('the fund document is generated from the template {string} without a period') do |_name|
  generate_with_dates { |template| FundDocGenerator.new(@fund, template, nil, nil, @user.id) }
end

# Each paragraph of the generated PDF or .docx, spacing collapsed
def generated_date_lines(document)
  document.file.download do |file|
    text = if document.file.original_filename.to_s.end_with?(".docx")
             docx_text(file.path)
           else
             PDF::Reader.new(file.path).pages.map(&:text).join("\n")
           end
    return text.split("\n").map(&:squish).compact_blank
  end
end

Then('the generated document shows {string}') do |line|
  lines = generated_date_lines(@generated_date_doc)
  expect(lines).to include(line), "expected #{line.inspect} in:\n#{lines.join("\n")}"
end

When('the record check reads {string} for the first commitment') do |_name|
  commitment = CapitalCommitment.last
  commitment.update!(investor_kyc: InvestorKyc.last) if commitment.investor_kyc.blank?
  commitment.update_column(:commitment_date, DOC_GEN_RECORD_DATE)
  @record_check = TemplateRecordCheck.call(SablonFieldReader.call(@date_template_path), record: commitment.reload).as_json
  expect(@record_check["available"]).to be(true), @record_check.inspect
end

def record_check_fields(key)
  @record_check[key].pluck("field").map { |field| field.delete_prefix("=") }
end

Then('the record check does not flag {string}') do |field|
  expect(record_check_fields("missing")).not_to include(field), @record_check.inspect
  expect(record_check_fields("not_evaluated")).not_to include(field), @record_check.inspect
end

Then('the record check could not evaluate {string}') do |field|
  expect(record_check_fields("not_evaluated")).to include(field), @record_check.inspect
end
