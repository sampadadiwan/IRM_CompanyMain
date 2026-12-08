# Fund Stats Agent — features/ai/fund_stats_agent.feature (FS-H1, FS-E1)

Given('the Fund Stats Agent is set up for the entity, sending to {string}') do |email|
  # The entity flag that shows the funds list button, and the agent as setup creates it
  @entity.support_agents.set!(:fund_stats_agent)
  @fund_stats_agent = FactoryBot.create(:support_agent, entity: @entity, agent_type: "FundStatsAgent",
                                                        name: "Fund Stats", enabled: true,
                                                        json_fields: { "reporting_period" => "Month",
                                                                       "show_totals" => "No", "email" => email })
end

Given('the Fund Stats Agent reporting period is {string}') do |period|
  @fund_stats_agent.update!(json_fields: @fund_stats_agent.json_fields.merge("reporting_period" => period))
end

# A commitment on the named fund for a new LP, dated as the step says
def fund_stats_commitment(fund_name, investor_name, date)
  fund = Fund.find_by!(entity_id: @entity.id, name: fund_name)
  # Investor.create! rather than the :investor factory, whose defaults pick a random entity
  investor = Investor.create!(entity_id: @entity.id, investor_name:, category: "LP",
                              primary_email: "#{investor_name.parameterize}@example.com")
  FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor:, commitment_date: date)
end

Given('the fund {string} has a commitment for {string} dated today') do |fund_name, investor_name|
  fund_stats_commitment(fund_name, investor_name, Time.zone.today)
end

Given('the fund {string} has a commitment for {string} dated 1 January this year') do |fund_name, investor_name|
  fund_stats_commitment(fund_name, investor_name, Time.zone.today.beginning_of_year)
end

Given('the fund {string} has a commitment for {string} dated {string}') do |fund_name, investor_name, date|
  fund_stats_commitment(fund_name, investor_name, Date.parse(date))
end

When('I run the Fund Stats Agent from the funds list') do
  ActionMailer::Base.deliveries.clear
  steps %(
    Given I am signed in as the current user
  )
  visit funds_path
  # The real button and popup a fund admin uses
  click_on "Run Fund Stats Agent"
  within("#run-fund-stats-agent-modal") { click_on "Run Agent" }
  # Jobs run inline in tests, so the email is sent within the request; wait for it to land
  begin
    Timeout.timeout(15) do
      sleep 0.25 until ActionMailer::Base.deliveries.any? { |m| m.subject.to_s.start_with?("Fund Stats Update") }
    end
  rescue Timeout::Error
    # Say why: what the page showed, and what the run itself recorded
    log = AgentExecutionLog.order(:id).last
    report = SupportAgentReport.order(:id).last
    raise "No Fund Stats email. Page: #{page.text.squish.truncate(400)} | " \
          "Last run: #{log&.attributes&.slice('status', 'error_message', 'result_summary').inspect} | " \
          "Last report: #{report&.status} #{report&.json_fields&.slice('steps', 'final_status').inspect}"
  end
end

# The text of the stats email sent to this address, tags stripped and whitespace squashed
def fund_stats_email_text(email)
  mail = ActionMailer::Base.deliveries.rfind { |m| m.subject.to_s.start_with?("Fund Stats Update") && m.to.include?(email) }
  expect(mail).to be_present, "No Fund Stats email was sent to #{email}"
  html = (mail.html_part || mail).body.decoded
  Nokogiri::HTML(html).text.squish
end

Then('the fund stats email to {string} shows {string} as {string}') do |email, label, value|
  # Each table row renders as its label cell followed by its value cell
  expect(fund_stats_email_text(email)).to include("#{label} #{value}")
end

Then('the fund stats email to {string} covers the current month') do |email|
  # The intro names the period from its first day to its last, in the email date format
  today = Time.zone.today
  from = I18n.l(today.beginning_of_month, format: :email, locale: :en)
  to = I18n.l(today.end_of_month, format: :email, locale: :en)
  expect(fund_stats_email_text(email)).to include("covering #{from} to #{to}")
end
