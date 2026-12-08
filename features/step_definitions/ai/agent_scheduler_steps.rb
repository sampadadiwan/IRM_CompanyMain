# Step definitions for Agent Scheduler feature tests
# 
#Creates an entity (company/organization) for testing
Given('an entity {string} exists') do |entity_name|
  @entity = FactoryBot.create(:entity, name: entity_name)
end

#Creates a support agent of specified type for the entity
Given('a support agent {string} of type {string} exists') do |agent_name, agent_type|
  @support_agent = FactoryBot.create(:support_agent, name: agent_name, agent_type: agent_type, entity: @entity, enabled: true)
end

# Creates a portfolio company investor for the entity (needed as target for PortfolioCompanyAgent)
Given('a portfolio company {string} exists for the entity') do |name|
  # Create an investor entity (the portfolio company itself)
  investor_entity = FactoryBot.create(:entity, name: name)

  @portfolio_company = FactoryBot.create(:investor,
    investor_entity: investor_entity,
    investor_name: name,
    entity: @entity,
    category: "Portfolio Company",
    primary_email: "contact@#{name.parameterize}.com"
  )
end

# Creates a schedule for the agent using a DataTable
Given('the agent has a schedule with:') do |table|
  # table.rows_hash converts:
  #   | frequency | daily |    =>    { "frequency" => "daily",
  #   | enabled   | true  |           "enabled" => "true" }
  attributes = table.rows_hash

  schedule_attrs = {
    support_agent: @support_agent,
    entity: @entity,
    frequency: attributes['frequency'],
    enabled: attributes['enabled'] == 'true',
    run_at_time: attributes['run_at_time'] || '09:00',
    timezone: attributes['timezone'] || 'UTC'
  }

  # Handle notification settings if provided
  schedule_attrs[:notify_on_failure] = attributes['notify_on_failure'] == 'true' if attributes.key?('notify_on_failure')
  schedule_attrs[:notify_on_success] = attributes['notify_on_success'] == 'true' if attributes.key?('notify_on_success')
  schedule_attrs[:notify_on_partial_success] = attributes['notify_on_partial_success'] == 'true' if attributes.key?('notify_on_partial_success')

  @schedule = FactoryBot.create(:agent_schedule, schedule_attrs)
end

# Sets run_at_time to a few minutes ahead so AgentDailySchedulerService doesn't skip it
Given("the schedule's run_at_time is in the future") do
  # run_at_time is a wall-clock time in the schedule's timezone: AgentDailySchedulerService takes its
  # hour and minute there. Writing a Time stored the app-zone (New Delhi) clock instead, which wraps
  # past midnight from 18:30 UTC, so the run looked already missed and these scenarios failed every
  # evening. Write the schedule zone's clock, kept within today so it never wraps.
  local = Time.current.in_time_zone(@schedule.timezone)
  @schedule.update!(run_at_time: [local + 5.minutes, local.end_of_day].min.strftime("%H:%M"))
end

# Forces next_run_at into the past so SchedulerPollingJob's .due scope picks it up
Given("the schedule's next_run_at is in the past") do
  @schedule.update_column(:next_run_at, 1.hour.ago)
end

# Runs AgentDailySchedulerService directly (same thing DailyMorningJob calls at line 47)
When('the daily morning job runs') do
  @execution_log_count_before = AgentExecutionLog.count
  AgentDailySchedulerService.new.call
end

# Runs SchedulerPollingJob directly — picks up schedules where next_run_at <= now
When('the scheduler polling job runs') do
  @execution_log_count_before = AgentExecutionLog.count
  SchedulerPollingJob.new.perform
end

Then("the schedule's next_run_at should be in the future") do
  expect(@schedule.reload.next_run_at).to be > Time.current
end

Then('no execution log should be created') do
  expect(AgentExecutionLog.count).to eq(@execution_log_count_before)
end


#Verifies that an execution log was created
Then('an execution log should be created') do
  expect(AgentExecutionLog.count).to be > @execution_log_count_before
  @execution_log = AgentExecutionLog.last
end

#Verifies the execution log has expected attributes
Then('the execution log should have:') do |table|
  attributes = table.rows_hash

  attributes.each do |key, expected_value|
    actual_value = @execution_log.send(key).to_s
    expect(actual_value).to eq(expected_value),
      "Expected #{key} to be '#{expected_value}', but got '#{actual_value}'"
  end
end


# --- Retry Setup ---
Given('the schedule has retry settings:') do |table|
  attributes = table.rows_hash
  @schedule.update!(
    retry_count: attributes['retry_count'].to_i,
    retry_interval_minutes: attributes['retry_interval_minutes'].to_i
  )
end


# --- Notification Setup ---
Given('a notification recipient user exists') do
  @notification_user = FactoryBot.create(:user, entity: @entity)
  @schedule.update!(failure_notification_user_ids: [@notification_user.id])
end

Given('the schedule has notification settings:') do |table|
  attributes = table.rows_hash
  update_attrs = {}
  update_attrs[:notify_on_success]         = attributes['notify_on_success'] == 'true'         if attributes.key?('notify_on_success')
  update_attrs[:notify_on_failure]         = attributes['notify_on_failure'] == 'true'         if attributes.key?('notify_on_failure')
  update_attrs[:notify_on_partial_success] = attributes['notify_on_partial_success'] == 'true' if attributes.key?('notify_on_partial_success')
  @schedule.update!(update_attrs)
end

Given('the test agent will raise on step two') do
  # Stub a method that PortfolioCompanyAgent actually has
  allow_any_instance_of(PortfolioCompanyAgent).to receive(:check_kpi_submission) do |_instance, ctx, **|
    raise StandardError, "Simulated error in check_kpi_submission"
  end
end


# --- Execution ---
When('the agent runner job executes') do
  # Stub notifications — prevents actual delivery, allows have_received assertions
  @notifier_double = double('notifier_delivered')
  allow(@notifier_double).to receive(:deliver_later)
  allow(AgentSchedulerNotifier).to receive(:with).and_return(@notifier_double)

  @mailer_double = double('mailer_action')
  allow(@mailer_double).to receive(:deliver_later)
  allow(@mailer_double).to receive(:agent_error_internal).and_return(@mailer_double)
  allow(AgentSchedulerMailer).to receive(:with).and_return(@mailer_double)

  @execution_log = AgentExecutionLog.last
  AgentRunnerJob.new.perform(@execution_log.id)
  @execution_log.reload
end



# --- Execution Assertions ---
Then('the execution log status should be {string}') do |status|
  expect(@execution_log.status).to eq(status)
end

Then('the error message should contain {string}') do |text|
  expect(@execution_log.error_message).to include(text)
end


Then('the last execution log status should be {string}') do |status|
  expect(@execution_log.status).to eq(status)
end


# --- Notification Assertions ---
Then('a failure notification should be sent to the configured users') do
  expect(AgentSchedulerNotifier).to have_received(:with).with(
    hash_including(email_method: :agent_failure)
  )
end

Then('a success notification should be sent to the configured users') do
  expect(AgentSchedulerNotifier).to have_received(:with).with(
    hash_including(email_method: :agent_success)
  )
end



Then('an internal error notification should be sent') do
  expect(AgentSchedulerMailer).to have_received(:with).with(
    hash_including(execution_log_id: @execution_log.id)
  )
end

# --- Run outcome counts (needs attention / skipped) ---

Then('the execution log summary should count {int} processed, {int} needing attention and {int} failed') do |processed, attention, failed|
  summary = @execution_log.result_summary.to_h.stringify_keys
  expect([summary["processed"].to_i, summary["needs_attention"].to_i, summary["failed"].to_i])
    .to eq([processed, attention, failed]), "result_summary: #{summary.inspect}"
end

# Renders the real success email for the run (the runner step stubs the mailer, so call through)
Then("the run's success email should say {string}") do |text|
  allow(AgentSchedulerMailer).to receive(:with).and_call_original
  # Same params AgentSchedulerNotifier#email_data passes
  mail = AgentSchedulerMailer.with(execution_log_id: @execution_log.id, user_id: @notification_user.id,
                                   entity_id: @entity.id).agent_success.message
  body = Nokogiri::HTML(mail.html_part ? mail.html_part.body.decoded : mail.body.decoded).text.squish
  expect(body).to include(text)
  # Never the raw stored hash
  expect(body).not_to include('"processed"')
end

# --- Stale runs ---

# A run of this schedule stuck in a status since some time ago (its worker died)
Given('an execution log of the schedule has been {string} since {int} {word} ago') do |status, amount, unit|
  started = amount.public_send(unit).ago
  @stale_log = AgentExecutionLog.create!(support_agent: @support_agent, entity: @entity, agent_schedule: @schedule,
                                         trigger_type: :scheduled, status: status, attempt_number: 1,
                                         created_at: started)
end

Given('failure notifications are recorded') do
  @notified_log_ids = []
  allow(AgentFailureNotifier).to receive(:new) do |log|
    notifier = double("failure notifier")
    allow(notifier).to receive(:notify_failure) { @notified_log_ids << log.id }
    notifier
  end
end

Then('that execution log status should be {string}') do |status|
  expect(@stale_log.reload.status).to eq(status)
end

Then('that execution log error should mention {string}') do |text|
  expect(@stale_log.reload.error_message.to_s).to include(text)
end

Then('a failure was notified for that execution log') do
  expect(@notified_log_ids).to include(@stale_log.id)
end

Then('no failure was notified') do
  expect(@notified_log_ids).to be_empty
end

# --- PortfolioCompanyAgent active window (scheduled batch runs only run inside it) ---

# A window from the period end to 400 days after it always contains today
Given("the agent's active window covers today") do
  @support_agent.update!(json_fields: @support_agent.json_fields.to_h.merge(
    "start_days_after_period_end" => "0", "end_days_after_period_end" => "400"
  ))
end

# 200-201 days after the last period end: the last quarter ended at most ~92 days ago, so never today
Given("today is outside the agent's active window") do
  @support_agent.update!(json_fields: @support_agent.json_fields.to_h.merge(
    "start_days_after_period_end" => "200", "end_days_after_period_end" => "201"
  ))
end
