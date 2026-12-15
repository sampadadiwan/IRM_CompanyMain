# Reporting account entries in portfolio reports
# (openspec/changes/portfolio-report-reporting-entries/design.md#worked-examples).
#
# Builds on "the Inflexor quarter data" (portfolio_report_quarter_metrics_steps.rb): the figures are account entries
# dated 30 Sep 2026 unless a row says otherwise, in crore (1 crore = 1,000,000,000 cents).

REPORTING_FIGURES_DATE = "2026-09-30".freeze

def reporting_figure_fund(name)
  name.present? ? Fund.find_by!(entity: @fund.entity, name:) : @fund
end

def reporting_figure_commitment(fund)
  @reporting_figure_commitments ||= {}
  @reporting_figure_commitments[fund.id] ||= begin
    steps %(Given there is an existing investor "name=Reporting LP")
    FactoryBot.create(:capital_commitment, fund:, entity: fund.entity, investor: @investor)
  end
end

# Columns: for ("Company A" or "the fund"), name, type, crore; optional: date, marked (Reporting / Accounting),
# fund (default the Inflexor fund), per investor ("yes" puts the figure on a commitment)
Given('the fund recorded these reporting figures:') do |table|
  table.hashes.each do |row|
    fund = reporting_figure_fund(row["fund"])
    company = row["for"] == "the fund" ? nil : Investor.find_by!(entity: fund.entity, investor_name: row["for"])
    AccountEntry.create!(
      entity: fund.entity, fund:, name: row["name"], entry_type: row["type"],
      reporting_date: Date.parse(row["date"].presence || REPORTING_FIGURES_DATE),
      amount_cents: crore_cents(row["crore"]), rule_for: row["marked"].presence || "Reporting",
      parent: company, capital_commitment: row["per investor"] == "yes" ? reporting_figure_commitment(fund) : nil
    )
  end
end

Given('Company C also invested in the fund') do
  @company_c = fund_metrics_company("Company C")
  instrument = FactoryBot.create(:investment_instrument, entity: @fund.entity, portfolio_company: @company_c, currency: "INR")
  fund_metrics_investment(@company_c, instrument, "2026-02-15", 100, 10)
end

Given('Company C is selected too') do
  @portfolio_companies << @company_c
end

Given('a second fund {string} in which Company A invested {int} crore on {string}') do |fund_name, crore, date|
  fund = FactoryBot.create(:fund, entity: @fund.entity, name: fund_name, currency: "INR")
  instrument = FactoryBot.create(:investment_instrument, entity: @fund.entity, portfolio_company: @company_a, currency: "INR")
  inflexor = @fund
  @fund = fund
  fund_metrics_investment(@company_a, instrument, date, 100, crore)
  @fund = inflexor
end

# "reporting.amount_invested" read off a fund's data, line or total: the decorated entry, or nil when not offered
def reporting_figure_at(fund_struct, path)
  group, field = path.split(".", 2)
  fund_struct.public_send(group).object[field]
end

def reporting_crore(entry)
  entry.object.amount_cents.to_d / CRORE_CENTS
end

def company_fund_data_in(name, fund_name)
  @company_report_data.fetch(name).fetch(:"#{fund_name.parameterize.underscore}_data").object
end

Then('the report data of {string} shows {string} of {string} crore') do |name, path, crore|
  step %(the report data of "#{name}" shows "#{path}" of "#{crore}" crore in "#{INFLEXOR_FUND}")
end

Then('the report data of {string} shows {string} of {string} crore in {string}') do |name, path, crore, fund_name|
  entry = reporting_figure_at(company_fund_data_in(name, fund_name), path)
  expect(entry).to be_present, "#{path} is not offered in #{fund_name} for #{name}"
  expect(reporting_crore(entry)).to eq(crore.to_d)
end

Then('the report data of {string} has no {string}') do |name, path|
  expect(reporting_figure_at(company_fund_data_in(name, INFLEXOR_FUND), path)).to be_nil
end

Then('the report data of {string} has no reporting figures in {string}') do |name, fund_name|
  data = company_fund_data_in(name, fund_name)
  expect(data.reporting.object.to_h).to be_empty
  expect(data.reporting_fund.object.to_h).to be_empty
end

Then('the line of {string} shows {string} of {string} crore') do |name, path, crore|
  entry = reporting_figure_at(fund_metrics_line(name), path)
  expect(entry).to be_present, "#{path} is not offered on the line of #{name}"
  expect(reporting_crore(entry)).to eq(crore.to_d)
end

Then('the total of {string} shows {string} of {string} crore') do |fund_name, path, crore|
  entry = reporting_figure_at(fund_total_named(fund_name), path)
  expect(entry).to be_present, "#{path} is not offered on the total of #{fund_name}"
  expect(reporting_crore(entry)).to eq(crore.to_d)
end

# Counts the SELECTs that read account entries while the block runs
def account_entry_reads(&)
  reads = 0
  counter = lambda do |*, payload|
    reads += 1 if payload[:sql].match?(/\ASELECT/i) && payload[:sql].include?("account_entries")
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
  reads
end

When('the report data of {string} is built for {string} to {string}, counting account entry reads') do |name, start_date, end_date|
  company = @portfolio_companies.find { |candidate| candidate.investor_name == name }
  @account_entry_reads = account_entry_reads do
    PortfolioReportDocGenerator.allocate.send(:add_fund_level_data, {}, company, Date.parse(start_date), Date.parse(end_date))
  end
end

When('the consolidated report data is built for {string} to {string}, counting account entry reads') do |start_date, end_date|
  @account_entry_reads = account_entry_reads do
    step %(the consolidated report data is built for "#{start_date}" to "#{end_date}")
  end
end

Then('account entries were read at most {int} times') do |budget|
  expect(@account_entry_reads).to be <= budget
end

Then('the {string} report for {string} shows the field {string} blank') do |template_name, company_name, field|
  lines = report_lines(company_report(template_name, company_name)).map(&:rstrip)
  expect(lines).to include("#{field}:"), "expected #{field} blank in:\n#{lines.join("\n")}"
end
