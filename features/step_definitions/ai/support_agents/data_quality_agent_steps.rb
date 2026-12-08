# Steps for features/ai/support_agents/data_quality_agent.feature

Given('a data quality agent runs every check without emailing') do
  @support_agent = SupportAgent.create!(
    entity: @fund.entity, name: "Data Quality", agent_type: "DataQualityAgent", enabled: true,
    json_fields: { "check_commitment_overflows" => "true", "check_missing_valuations" => "true",
                   "check_stale_fx_rates" => "true", "send_report" => "false" }
  )
end

Given('the commitment has collected more than it committed') do
  @capital_commitment.update_columns(collected_amount_cents: @capital_commitment.committed_amount_cents + 100_00)
end

# A scheduled run: no step report passed in, no user
When('the data quality agent runs for the fund on a schedule') do
  allow(LlmService).to receive(:ruby_llm_chat).and_return(double("chat", ask: double(content: "mocked response")))
  allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to)
  @dq_result = DataQualityAgent.call(support_agent_id: @support_agent.id, target: @fund)
  @dq_report = SupportAgentReport.where(owner: @fund, support_agent: @support_agent).order(:id).last
end

Then('the data quality run should succeed') do
  expect(@dq_result.success?).to be(true), "the run ended on the failure track"
  expect(@dq_report).to be_present
end

Then('the data quality report should list a commitment issue mentioning {string}') do |text|
  issues = Array(@dq_report.json_fields["commitment_issues"])
  expect(issues.map { |i| i["message"].to_s }).to include(a_string_including(text)), "commitment_issues: #{issues.inspect}"
end

Then('the data quality report should list no commitment issues') do
  expect(Array(@dq_report.json_fields["commitment_issues"])).to be_empty
end

Then('the data quality report should hold a health score of {int}') do |score|
  expect(@dq_report.json_fields["health_score"]).to eq(score)
end

Then('the data quality report should hold the result of {int} checks') do |count|
  expect(Array(@dq_report.json_fields["check_results"]).size).to eq(count)
end
