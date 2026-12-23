# Builds the sample workbook for the onboarding import (public/sample_uploads/investor_onboardings.xlsx)
# from InvestorOnboarding::COLUMNS, so the sample always has exactly the columns the importer
# reads. Required columns carry a "*" like the other import samples (stripped on import).
#
# Regenerate after changing COLUMNS:  bin/rails investor_onboarding:sample
module InvestorOnboardingSampleSheet
  PATH = Rails.public_path.join('sample_uploads/investor_onboardings.xlsx')

  # Header => cell, for three illustrative rows: a minimal one, one using every section, and a second KYC and
  # commitment for that same stakeholder (same name and primary email)
  EXAMPLES = [
    { "Stakeholder Name" => "Asha Rao", "Primary Email" => "asha@example.com", "Category" => "Prospective" },
    { "Stakeholder Name" => "Meridian Family Office", "Primary Email" => "ops@meridian.example.com", "Category" => "Prospective",
      "Tags" => "HNI, Referral", "First Name" => "Ravi", "Last Name" => "Menon", "Email" => "ravi@meridian.example.com", "Country Code" => "91", "Phone" => "9876543210", "Notification Topics" => "Commitment, KYC",
      "Kyc Type" => "Non Individual", "Pan/Tax Id" => "AABCM1234D", "Investor Signatory Emails" => "ravi@meridian.example.com, cfo@meridian.example.com",
      "Fund" => "Your Fund Name", "Commitment Date" => "2026-12-01", "Committed Amount" => "0",
      "Fund Close" => "First Close", "Folio Id" => "F-001", "Commitment Template" => "Commitment Agreement", "Generate Document" => "Yes", "Advisor Email" => "advisor@example.com",
      "Advisor First Name" => "Priya", "Advisor Last Name" => "Nair", "Advisor Firm" => "Nair Advisory LLP", "Advisor Notification Topics" => "Commitment", "Send Kyc Email" => "Yes" },
    { "Stakeholder Name" => "Meridian Family Office", "Primary Email" => "ops@meridian.example.com", "Category" => "Prospective",
      "Kyc Type" => "Individual", "Fund" => "Your Fund Name", "Commitment Date" => "2026-12-01", "Committed Amount" => "0",
      "Fund Close" => "First Close", "Folio Id" => "F-002" }
  ].freeze

  # The header as written in the sheet: required ones starred
  def self.header_for(column)
    ImportInvestorOnboarding::REQUIRED_HEADERS.include?(column.header) ? "#{column.header}*" : column.header
  end

  def self.write(path = PATH)
    columns = InvestorOnboarding.columns
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Onboarding") do |sheet|
      sheet.add_row(columns.map { |c| header_for(c) })
      EXAMPLES.each { |example| sheet.add_row(columns.map { |c| example[c.header] }) }
      add_heading_comments(sheet, columns)
    end
    add_column_guide(package.workbook, columns)
    package.serialize(path.to_s)
    path
  end

  # Each heading's help, shown when it is hovered over: the same text as on the upload page. Not read on import.
  def self.add_heading_comments(sheet, columns)
    columns.each_with_index do |column, index|
      # A blank author: the library prints any other as a "Name:" line above the text
      comment = sheet.add_comment(ref: Axlsx.cell_r(index, 0), author: "", text: column.help, visible: false)
      # The library's box (2 columns by 4 rows) cuts off the longer texts
      comment.vml_shape.right_column = index + 4
      comment.vml_shape.bottom_row = 12
    end
  end

  # The same help on a sheet of its own, for viewers that do not show comments. The import reads only the first sheet.
  def self.add_column_guide(workbook, columns)
    bold = workbook.styles.add_style(b: true)
    wrap = workbook.styles.add_style(alignment: { wrap_text: true, vertical: :top })
    workbook.add_worksheet(name: "Column guide") do |sheet|
      sheet.add_row(["Column (* = required)", "What to enter"], style: bold)
      columns.each { |column| sheet.add_row([header_for(column), column.help], style: wrap) }
      sheet.column_widths 30, 110
    end
  end
end
