# Steps for features/ai/support_agents/deals_report_agent.feature

Given('a deals report agent emails {string}') do |email|
  @support_agent = SupportAgent.create!(entity: @entity, name: "Deals Report", agent_type: "DealsReportAgent",
                                        enabled: true, json_fields: { "report_recipients" => email })
end

Given('the deal has a task {string} due in {int} days') do |text, days|
  Task.create!(entity: @entity, owner: @deal, user: @user, details: text, due_date: Time.zone.today + days, completed: false)
end

Given('the deal has a task {string} that was due {int} days ago') do |text, days|
  Task.create!(entity: @entity, owner: @deal, user: @user, details: text, due_date: Time.zone.today - days, completed: false)
end

When('the deals report agent runs') do
  allow(LlmService).to receive(:ruby_llm_chat).and_return(double("chat", ask: double(content: "mocked response")))
  allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to)
  ActionMailer::Base.deliveries.clear
  # Mail is sent with deliver_later; jobs run inline in tests
  @deals_result = DealsReportAgent.call(support_agent_id: @support_agent.id, target: @entity)
end

def deals_report_mail_text
  mail = ActionMailer::Base.deliveries.find { |m| m.subject.to_s.start_with?("Deal Fundraising Update") }
  expect(mail).to be_present, "no deals report email; sent: #{ActionMailer::Base.deliveries.map(&:subject).inspect}"
  Nokogiri::HTML(mail.html_part ? mail.html_part.body.decoded : mail.body.decoded).text.squish
end

Then('a deals report email should be sent to {string}') do |email|
  mail = ActionMailer::Base.deliveries.find { |m| m.subject.to_s.start_with?("Deal Fundraising Update") }
  expect(mail).to be_present, "no deals report email; sent: #{ActionMailer::Base.deliveries.map(&:subject).inspect}"
  expect(mail.to).to include(email)
end

Then('the deals report email should mention {string}') do |text|
  expect(deals_report_mail_text).to include(text)
end

Then('the deals report email should not mention {string}') do |text|
  expect(deals_report_mail_text).not_to include(text)
end
