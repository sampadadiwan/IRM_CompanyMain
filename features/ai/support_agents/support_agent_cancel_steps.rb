# Steps for features/ai/support_agents/support_agent_cancel.feature

# Inside the KPI step, cancel the run the way support_agents#cancel does: a separate read of the
# report, its cancel fields written and saved, while the job still holds its own copy.
Given('the user will cancel the run while it checks KPIs') do
  allow_any_instance_of(PortfolioCompanyAgent).to receive(:check_kpi_submission) do |_agent, ctx, **|
    row = SupportAgentReport.find(ctx[:support_agent_report].id)
    row.json_fields["cancelled_at"] = Time.current.iso8601
    row.json_fields["cancelled_by_user_id"] = @user.id
    row.json_fields["final_status"] = "cancelled"
    row.status = :failed
    row.json_fields_will_change!
    row.save!
    true
  end
end

# What the agent page's Run Now does for one company: the job with the step view
When('the agent runs for the portfolio company {string} with the step view') do |name|
  company = Investor.find_by!(investor_name: name, entity: @entity)
  SupportAgentJob.perform_now(support_agent_id: @support_agent.id, target_id: company.id, target_type: "Investor",
                              user_id: @user.id, with_steps: true, execution_mode: :single_company_with_steps)
end

def cancel_feature_report(name)
  company = Investor.find_by!(investor_name: name, entity: @entity)
  SupportAgentReport.where(owner: company, support_agent: @support_agent).order(:id).last
end

Then("the agent's report for {string} should stay {string}") do |name, status|
  expect(cancel_feature_report(name).final_status).to eq(status)
end

Then("the agent's report for {string} should not be {string}") do |name, status|
  expect(cancel_feature_report(name).final_status).not_to eq(status)
end

Then('the report step {string} for {string} should still be {string}') do |step_id, name, status|
  step = Array(cancel_feature_report(name).json_fields["steps"]).find { |s| s["id"].to_s == step_id || s["step"].to_s == step_id }
  expect(step).to be_present, "no step #{step_id} on the report"
  expect(step["status"]).to eq(status)
end

Then("the agent's latest execution log should be {string} with {string}") do |status, message|
  log = AgentExecutionLog.where(support_agent: @support_agent).order(:id).last
  expect(log.status).to eq(status)
  expect(log.error_message.to_s).to include(message)
end
