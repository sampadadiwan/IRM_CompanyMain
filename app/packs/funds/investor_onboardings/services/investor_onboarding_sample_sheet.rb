# Builds the sample workbook for the onboarding import (public/sample_uploads/investor_onboardings.xlsx)
# from InvestorOnboarding::COLUMNS, so the sample always has exactly the columns the importer
# reads. Required columns carry a "*" like the other import samples (stripped on import).
#
# Regenerate after changing COLUMNS:  bin/rails investor_onboarding:sample
module InvestorOnboardingSampleSheet
  PATH = Rails.public_path.join('sample_uploads/investor_onboardings.xlsx')

  # Header => cell, for two illustrative rows: a minimal one, and one using every section
  EXAMPLES = [
    { "Stakeholder Name" => "Asha Rao", "Primary Email" => "asha@example.com", "Category" => "Prospective" },
    { "Stakeholder Name" => "Meridian Family Office", "Primary Email" => "ops@meridian.example.com", "Category" => "Prospective",
      "Tags" => "HNI, Referral", "First Name" => "Ravi", "Last Name" => "Menon", "Country Code" => "91", "Phone" => "9876543210", "Notification Topics" => "Commitment, KYC",
      "Kyc Type" => "Non Individual", "Pan/Tax Id" => "AABCM1234D", "Investor Signatory Emails" => "ravi@meridian.example.com, cfo@meridian.example.com",
      "Fund" => "Your Fund Name", "Commitment Date" => "2026-12-01", "Committed Amount" => "0",
      "Fund Close" => "First Close", "Folio Id" => "F-001", "Commitment Template" => "Commitment Agreement", "Generate Document" => "Yes", "Advisor Email" => "advisor@example.com",
      "Advisor First Name" => "Priya", "Advisor Last Name" => "Nair", "Advisor Firm" => "Nair Advisory LLP", "Advisor Notification Topics" => "Commitment", "Send Kyc Email" => "Yes" }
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
    end
    package.serialize(path.to_s)
    path
  end
end
