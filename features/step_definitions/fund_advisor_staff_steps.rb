# frozen_string_literal: true

# Fund Advisors count as staff of the firms they advise (EntityStaff), wherever they are switched.
# Worked examples: openspec/changes/fund-advisor-staff-notifications/design.md#worked-examples
#   features/advisor/fund_advisor_staff.feature                pickers and checks (② ③)
#   features/advisor/fund_advisor_staff_notifications.feature  recipients and delivery (④ ⑤ ⑥)
#
# The cast is design.md "Shared setup": Acme Ventures (Priya, Raj), Birch Capital, Cedar Partners (Carl) and the
# advisors of Meritage Accounting Group (Bob, Frank, Maggie, Rita, Dana, Ian). BaseNotifier skips email_enabled in
# the test env, so delivery is asserted by asking the stored notification's email_enabled, as
# investor_advisor_own_investor_access_steps.rb does.

module FundAdvisorStaffWorld
  FIRMS = {
    "Acme Ventures" => "Investment Fund",
    "Birch Capital" => "Investment Fund",
    "Cedar Partners" => "Investment Fund",
    "Meritage Accounting Group" => "Investor Advisor"
  }.freeze

  # first name → last name, home firm, roles at home, grants { firm => roles }, Acme Fund I edit access, inactive
  CAST = {
    "Priya" => { last: "Shah", home: "Acme Ventures", roles: %i[company_admin approver] },
    "Raj" => { last: "Mehta", home: "Acme Ventures", roles: %i[employee], fund_edit: true },
    "Carl" => { last: "Ng", home: "Cedar Partners", roles: %i[company_admin] },
    "Bob" => { last: "Lee", grants: { "Acme Ventures" => %w[employee], "Birch Capital" => %w[employee] }, fund_edit: true },
    "Frank" => { last: "Stevens", grants: { "Acme Ventures" => %w[employee approver], "Birch Capital" => %w[employee company_admin] },
                 fund_edit: true },
    "Maggie" => { last: "June", grants: { "Acme Ventures" => %w[employee], "Birch Capital" => %w[employee] }, tags: "Tasks" },
    "Rita" => { last: "Cole", grants: { "Acme Ventures" => %w[rm] }, tags: "Tasks" },
    "Dana" => { last: "Park", grants: { "Acme Ventures" => %w[investor] } },
    "Ian" => { last: "Ross", grants: { "Acme Ventures" => %w[employee approver] }, fund_edit: true, inactive: true }
  }.freeze

  def fas_firm(name)
    @fas_firms ||= {}
    @fas_firms[name] ||= Entity.find_by(name:) || begin
      firm = FactoryBot.create(:entity, name:, entity_type: FIRMS.fetch(name), enable_funds: true, currency: "USD")
      firm.permissions.set(:enable_investor_advisors)
      firm.permissions.set(:enable_workflow_templates)
      firm.save!
      firm
    end
  end

  def fas_fund
    @fas_fund ||= begin
      acme = fas_firm("Acme Ventures")
      fund = FactoryBot.create(:fund, entity: acme, name: "Acme Fund I", currency: "USD", unit_types: nil)
      investor_entity = FactoryBot.create(:entity, name: "Harbor Pension", entity_type: "Investor")
      investor = FactoryBot.create(:investor, entity: acme, investor_entity:, investor_name: "Harbor Pension")
      commitment = FactoryBot.build(:capital_commitment, fund:, entity: acme, investor:, unit_type: nil,
                                                         folio_currency: "USD", orig_folio_committed_amount_cents: 500_000_000)
      expect(CapitalCommitmentCreate.call(capital_commitment: commitment)).to be_success
      fund
    end
  end

  def fas_email(first)
    "#{first.downcase}.#{CAST.fetch(first)[:last].downcase}@fas.test"
  end

  def fas_user(name)
    @fas_users ||= {}
    @fas_users[name] ||= User.with_deleted.find_by(email: fas_email(name)) || fas_create_user(name)
    @fas_users[name].reload
  end

  def fas_create_user(name)
    spec = CAST.fetch(name)
    home = fas_firm(spec[:home] || "Meritage Accounting Group")
    user = FactoryBot.create(:user, entity: home, first_name: name, last_name: spec[:last], email: fas_email(name))
    Array(spec[:roles]).each { |role| user.add_role(role) }
    if spec[:grants]
      user.add_role(:investor_advisor)
      user.update_columns(advisor_entity_id: home.id, advisor_entity_roles: "investor_advisor")
      spec[:grants].each { |firm, roles| fas_grant!(user, fas_firm(firm), roles) }
    end
    if spec[:fund_edit]
      AccessRight.create!(entity_id: fas_fund.entity_id, owner: fas_fund, user_id: user.id, notify: false,
                          permissions: %i[create read update destroy])
    end
    user.update_columns(tag_list: spec[:tags]) if spec[:tags]
    user.update_columns(active: false) if spec[:inactive]
    user.reload
  end

  # The Company menu → Advisors grant, saved as the existing advisor steps do
  def fas_grant!(user, firm, roles)
    grant = InvestorAdvisor.new(entity_id: firm.id, email: user.email, allowed_roles: roles)
    grant.permissions.set(:enable_funds)
    grant.user = user
    grant.save(validate: false)
    grant
  end

  def fas_grant(name, firm_name)
    InvestorAdvisor.find_by!(user_id: fas_user(name).id, entity_id: fas_firm(firm_name).id)
  end

  def fas_switch(name, firm_name)
    fas_grant(name, firm_name).switch(fas_user(name))
  end

  # What a request does for the person: Current.user and the audit user (maker–checker records preparers this way)
  def fas_as(name, &)
    user = fas_user(name)
    ApprovalMakerCache.reset
    result = Current.set(user:) { Audited.audit_class.as_user(user, &) }
    ApprovalMakerCache.reset
    result
  end

  def fas_call(name)
    CapitalCall.find_by!(name:)
  end

  def fas_create_call(name)
    call = CapitalCall.new(entity: fas_fund.entity, fund: fas_fund, name:, percentage_called: 10,
                           call_basis: "Percentage of Commitment", fund_closes: ["All"],
                           close_percentages: { "First Close" => "10" },
                           call_date: Date.new(2027, 1, 6), due_date: Date.new(2027, 1, 20))
    expect(CapitalCallCreate.call(capital_call: call)).to be_success, call.errors.full_messages.to_sentence
    call.reload
  end

  def fas_names(list)
    list.split(/,| and /).map(&:strip).compact_blank
  end

  # Recipients of the maker–checker events of a kind
  def fas_maker_checker_recipients(kind)
    MakerCheckerNotifier.all.select { |event| event.params.to_h.with_indifferent_access[:kind] == kind }
                        .flat_map { |event| event.notifications.map(&:recipient_id) }
  end

  def fas_notifications_for(name, notifier)
    Noticed::Notification.joins(:event).where(recipient_id: fas_user(name).id, noticed_events: { type: notifier.name })
  end

  def fas_staff_labels(firm_name)
    EntityStaff.picker_options(fas_firm(firm_name)).map(&:first)
  end

  # A bare integration session per person (no JavaScript), as maker_checker_steps.rb does
  def fas_request(name, verb, path, params: {})
    @fas_browsers ||= {}
    browser = @fas_browsers[name] ||= begin
      session = ActionDispatch::Integration::Session.new(Rails.application)
      session.post("/users/sign_in", params: { user: { email: fas_user(name).email, password: "password" } })
      session
    end
    browser.public_send(verb, path, params:)
    @fas_flash = browser.request.flash.to_h.values.join(" ")
    3.times do
      break unless browser.response.redirect?

      browser.follow_redirect!
    end
    @fas_page = browser.response.body
  end

  def fas_page_text
    Capybara.string(@fas_page.to_s).text.squish
  end

  def fas_workflow_template(actors:, owner: nil)
    acme = fas_firm("Acme Ventures")
    template = WorkflowTemplate.create!(entity: acme, name: "MAG Quarterly Close", workflowable_type: "Folder",
                                        reminder_interval_days: 2)
    template.workflow_steps.create!(name: "Senior review", states: "Approved,Rejected", quorum_rule: "any_one",
                                    on_reject_rule: "stop", position: 1, owner_user: owner,
                                    actor_user_ids: actors.map(&:id))
    template
  end

  def fas_launch_workflow(template)
    acme = fas_firm("Acme Ventures")
    folder = Folder.create!(name: "Q4 2026", entity: acme, parent: acme.root_folder || Folder.find_by(entity: acme, level: 0))
    folder.create_workflow_assignment!(workflow_template: template, created_by: fas_user("Priya"))
    @fas_instance = WorkflowInstanceLaunch.call(workflowable: folder, launched_by: fas_user("Priya"))[:instance]
  end
end
World(FundAdvisorStaffWorld)

Before("@fund_advisor_staff") do
  ApprovalMakerCache.reset
end

After("@fund_advisor_staff") do
  travel_back
end

# ── Setup ────────────────────────────────────────────────────────────────────

Given("the Fund Advisor staff cast exists") do
  FundAdvisorStaffWorld::CAST.each_key { |name| fas_user(name) }
  fas_firm("Acme Ventures").entity_setting.update!(approval_maker_checker: true, weekly_task_digest_enabled: true)
  fas_firm("Birch Capital").entity_setting.update!(weekly_task_digest_enabled: true)
  # Everyone with a Birch grant starts the day working in Birch
  %w[Bob Frank Maggie].each { |name| fas_switch(name, "Birch Capital") }
end

Given("{string} is working in {string}") do |name, firm|
  fas_switch(name, firm)
  expect(fas_user(name).entity_id).to eq(fas_firm(firm).id)
end

Given("{string} is at home") do |name|
  user = fas_user(name)
  InvestorAdvisor.revert(user, nil) if user.investor_advisor?
  expect(fas_user(name).entity_id).to eq(fas_firm("Meritage Accounting Group").id)
end

Given("{string} prepared the call {string}") do |name, call|
  # An advisor prepares inside the firm, as in the app
  fas_switch(name, "Acme Ventures") if FundAdvisorStaffWorld::CAST.fetch(name)[:grants].present?
  fas_as(name) { fas_create_call(call) }
end

Given("{string} has no edit access to Acme Fund I") do |name|
  AccessRight.where(owner: fas_fund, user_id: fas_user(name).id).find_each(&:destroy)
end

Given("{string}'s grant on {string} is deleted") do |name, firm|
  fas_grant(name, firm).destroy
end

Given("{string} is deactivated as a company") do |firm|
  fas_firm(firm).update_columns(active: false)
end

Given("a staff member named {string} exists at Acme") do |first_name|
  FactoryBot.create(:user, entity: fas_firm("Acme Ventures"), first_name:, last_name: "Test")
end

# ── ② ③ pickers and checks ───────────────────────────────────────────────────

Then("the staff of {string} are listed as:") do |firm, table|
  expect(fas_staff_labels(firm)).to match_array(table.raw.flatten)
end

Then("{string} is listed once as staff of {string}") do |label, firm|
  expect(fas_staff_labels(firm).count(label)).to eq(1)
end

When("{string} opens New Task") do |name|
  fas_request(name, :get, "/tasks/new")
end

Then("the Assigned to list offers {string}") do |label|
  options = Capybara.string(@fas_page).all("#task_assigned_to_id option").map(&:text)
  expect(options).to include(label)
end

Then("the Assigned to list does not offer {string}") do |name|
  options = Capybara.string(@fas_page).all("#task_assigned_to_id option").map(&:text)
  expect(options.grep(/#{Regexp.escape(name)}/)).to be_empty
end

Then("the page shows the name {string} as text") do |name|
  expect(@fas_page).to include(ERB::Util.html_escape(name))
  expect(@fas_page).not_to include(name)
end

When("{string} saves a task assigned to {string}") do |author, assignee|
  @fas_task = Task.new(entity: fas_firm("Acme Ventures"), owner: fas_firm("Acme Ventures"), user: fas_user(author),
                       details: "Review Acme Capital Call #7", due_date: Date.new(2027, 1, 13),
                       assigned_to: fas_user(assignee))
  fas_as(author) { @fas_task_saved = @fas_task.save }
end

Then("the advisor-staff task is saved") do
  expect(@fas_task_saved).to be(true), @fas_task.errors.full_messages.to_sentence
end

Then("the advisor-staff task is refused with {string}") do |message|
  expect(@fas_task_saved).to be false
  expect(@fas_task.errors.full_messages).to include(message)
end

When("Acme imports a task assigned to {string}") do |email|
  path = Rails.root.join("tmp", "fas_tasks_#{SecureRandom.hex(4)}.xlsx")
  package = Axlsx::Package.new
  package.workbook.add_worksheet(name: "Sheet1") do |sheet|
    sheet.add_row(ImportTask::STANDARD_HEADERS)
    sheet.add_row(["Imported review", "Pending", "2027-01-13", "Finance", email, "Entity", "Acme Ventures", "No", "No", nil, nil, nil])
  end
  package.serialize(path.to_s)
  @fas_upload = ImportUpload.create!(entity: fas_firm("Acme Ventures"), owner: fas_firm("Acme Ventures"), import_type: "Task",
                                     name: "Import tasks", user_id: fas_user("Priya").id, import_file: File.open(path))
  fas_as("Priya") { ImportUploadJob.perform_now(@fas_upload.id) }
  @fas_upload.reload
  File.delete(path)
end

Then("the imported task is assigned to {string}") do |name|
  expect(@fas_upload.failed_row_count).to eq(0)
  expect(Task.find_by!(entity: fas_firm("Acme Ventures"), assigned_to: fas_user(name))).to be_present
end

Then("the import row fails with {string}") do |message|
  expect(@fas_upload.failed_row_count).to eq(1)
  # import_result_rows (date_range_sanity.rb) reads the attached results sheet
  expect(import_result_rows(@fas_upload).join(" ")).to include(message)
end

When("Priya saves a workflow step with owner {string} and actors {string}") do |owner, actors|
  template = WorkflowTemplate.create!(entity: fas_firm("Acme Ventures"), name: "Review #{SecureRandom.hex(2)}",
                                      workflowable_type: "Folder")
  @fas_step = template.workflow_steps.build(name: "Manager review", states: "Approved,Rejected", quorum_rule: "any_one",
                                            on_reject_rule: "stop", position: 1,
                                            owner_user: owner.present? ? fas_user(owner) : nil,
                                            actor_user_ids: fas_names(actors).map { |n| fas_user(n).id })
  @fas_step_saved = @fas_step.save
end

Then("the workflow step is saved") do
  expect(@fas_step_saved).to be(true), @fas_step.errors.full_messages.to_sentence
end

Then("the workflow step is refused with {string}") do |message|
  expect(@fas_step_saved).to be false
  expect(@fas_step.errors.full_messages).to include(message)
end

Given("a weekly recurring task is assigned to {string}") do |name|
  @fas_rule = TaskRecurrenceRule.create!(entity: fas_firm("Acme Ventures"), start_date: Date.new(2027, 1, 4),
                                         rrule: "FREQ=WEEKLY;BYDAY=FR",
                                         task_template_payload: { details: "Friday payment confirmations",
                                                                  category: "IR", entity_id: fas_firm("Acme Ventures").id,
                                                                  assigned_to_id: fas_user(name).id })
end

When("the recurring task generator runs") do
  travel_to(Time.zone.parse("2027-01-05 01:00:00")) { RecurringTaskGeneratorJob.perform_now }
end

Then("recurring tasks are created for {string}") do |name|
  tasks = Task.where(task_recurrence_rule: @fas_rule)
  expect(tasks).not_to be_empty
  expect(tasks.pluck(:assigned_to_id).uniq).to eq([fas_user(name).id])
end

# ── ④ recipient lists ────────────────────────────────────────────────────────

When("{string} asks for approval of {string}") do |name, call|
  @fas_result = MakerCheckerNotices.request(fas_call(call), fas_user(name))
  @fas_flash = MakerCheckerNotices.request_flash(@fas_result, fas_call(call)).last
end

Then("the request flash says {string}") do |text|
  expect(@fas_flash).to eq(text)
end

Then("only {string} are asked to approve") do |names|
  expect(fas_maker_checker_recipients("approval_request")).to match_array(fas_names(names).map { |n| fas_user(n).id })
end

Then("{string} is asked to approve exactly once") do |name|
  expect(fas_maker_checker_recipients("approval_request").count(fas_user(name).id)).to eq(1)
end

When("{string} withdraws the approval of {string} by changing its figures") do |name, call|
  MakerCheckerNotices.withdrawn(fas_call(call), fas_user(name))
end

Then("only {string} are told the approval was withdrawn") do |names|
  expect(fas_maker_checker_recipients("approval_withdrawn")).to match_array(fas_names(names).map { |n| fas_user(n).id })
end

When("{string} turns maker-checker off") do |name|
  MakerCheckerNotices.switched_off(fas_firm("Acme Ventures").entity_setting, fas_user(name))
end

Then("only {string} are told maker-checker was turned off") do |names|
  expect(fas_maker_checker_recipients("maker_checker_off")).to match_array(fas_names(names).map { |n| fas_user(n).id })
end

Given("{string} has {int} delayed tasks at {string}") do |name, count, firm|
  count.times do |i|
    task = Task.new(entity: fas_firm(firm), owner: fas_firm(firm), details: "#{firm} task #{i + 1}",
                    due_date: Date.new(2026, 12, 30), assigned_to: fas_user(name))
    task.send_notification_flag = false
    task.save!
  end
end

When("the weekly digest runs") do
  ActionMailer::Base.deliveries.clear
  travel_to(Time.zone.parse("2027-01-08 11:30:00")) { WeeklyTaskDigestJob.perform_now }
end

Then("{string} gets the {string} digest counting {int} delayed") do |name, firm, delayed|
  event = WeeklyTaskDigestNotifier.all.find do |e|
    e.params.to_h.with_indifferent_access[:entity_id].to_i == fas_firm(firm).id &&
      e.notifications.any? { |n| n.recipient_id == fas_user(name).id }
  end
  expect(event).to be_present, "no #{firm} digest for #{name}"
  expect(event.params.to_h.with_indifferent_access[:delayed_count].to_i).to eq(delayed)
end

Then("{string} gets no digest") do |name|
  expect(fas_notifications_for(name, WeeklyTaskDigestNotifier)).to be_empty
end

# ── ⑤ delivery gate ──────────────────────────────────────────────────────────

Then("the task email to {string} is sent") do |name|
  notification = fas_notifications_for(name, TaskNotifier).last
  expect(notification).to be_present
  expect(notification.email_enabled).to be true
end

When("{string} edits the task's details") do |name|
  fas_as(name) { @fas_task_saved = @fas_task.update(details: "Review Acme Capital Call #7 — updated") }
end

Then("the latest task email to {string} is not sent") do |name|
  notification = fas_notifications_for(name, TaskNotifier).order(:created_at, :id).last
  expect(notification).to be_present
  expect(notification.email_enabled).to be false
end

When("the task notice is also addressed to {string}") do |name|
  TaskNotifier.with(record: @fas_task, entity_id: @fas_task.entity_id).deliver(fas_user(name), enqueue_job: false)
end

Then("the task email to {string} is not sent") do |name|
  notification = fas_notifications_for(name, TaskNotifier).last
  expect(notification).to be_present
  expect(notification.email_enabled).to be false
end

When("a KYC updated notice for Harbor Pension is addressed to {string}") do |name|
  acme = fas_firm("Acme Ventures")
  investor = Investor.find_by!(entity: acme, investor_name: "Harbor Pension")
  kyc = FactoryBot.create(:investor_kyc, entity: acme, investor:, kyc_type: "individual", verified: true)
  recipient = fas_user(name)
  event = InvestorKycNotifier.with(record: kyc, entity_id: acme.id, email_method: "notify_kyc_updated",
                                   msg: "KYC updated for #{kyc.full_name}", user_id: recipient.id)
  event.save!
  @fas_kyc_notification = InvestorKycNotifier::Notification.create!(event:, recipient:)
end

Then("the KYC email is not sent") do
  expect(@fas_kyc_notification.email_enabled).to be false
end

Then("{string} gets one task notification") do |name|
  expect(fas_notifications_for(name, TaskNotifier).count).to eq(1)
end

Given("a workflow on Acme names {string} as actors") do |names|
  @fas_template = fas_workflow_template(actors: fas_names(names).map { |n| fas_user(n) })
end

Given("a workflow on Acme names {string} as actor") do |name|
  @fas_template = fas_workflow_template(actors: [fas_user(name)])
end

When("the workflow starts") do
  fas_launch_workflow(@fas_template)
end

When("the workflow reminder job runs {int} days later") do |days|
  travel_to(Time.zone.now + days.days) { WorkflowAutoReminderJob.perform_now }
end

Then("the workflow {string} email to {string} is sent") do |method, name|
  notification = fas_notifications_for(name, WorkflowNotifier).find do |n|
    n.event.params.to_h.with_indifferent_access[:email_method].to_s == method
  end
  expect(notification).to be_present, "no #{method} notification for #{name}"
  expect(notification.email_enabled).to be true
end

Then("the workflow {string} email to {string} is not sent") do |method, name|
  notification = fas_notifications_for(name, WorkflowNotifier).find do |n|
    n.event.params.to_h.with_indifferent_access[:email_method].to_s == method
  end
  expect(notification.nil? || !notification.email_enabled || !notification.custom_notification_body_present?).to be true
end

Given("the workflow template does not send email") do
  @fas_template.update!(notify_by_email: false)
end

Given("Acme sends workflow messages on WhatsApp") do
  acme = fas_firm("Acme Ventures")
  acme.permissions.set(:enable_whatsapp)
  acme.save!
  @fas_template.update!(notify_by_whatsapp: true)
  fas_user("Frank").update_columns(whatsapp_enabled: true)
end

Then("the workflow WhatsApp goes to {string}") do |name|
  notification = fas_notifications_for(name, WorkflowNotifier).last
  sent = []
  allow_any_instance_of(WhatsappGeneralNotification).to receive(:perform) { |*_args| sent << name }
  delivery = DeliveryMethods::EmployeeWhatsApp.new
  delivery.instance_variable_set(:@notification, notification)
  delivery.instance_variable_set(:@event, notification.event)
  delivery.deliver
  expect(sent).to eq([name])
end

Given("Maggie's firm is an LP of Acme Fund I with Maggie as its contact, email off") do
  mag = fas_firm("Meritage Accounting Group")
  investor = FactoryBot.create(:investor, entity: fas_firm("Acme Ventures"), investor_entity: mag, investor_name: mag.name)
  InvestorAccess.create!(investor:, user: fas_user("Maggie"), entity_id: investor.entity_id, email: fas_user("Maggie").email,
                         first_name: "Maggie", last_name: "June", approved: true, email_enabled: false)
  acme = fas_firm("Acme Ventures")
  @fas_lp_document = FactoryBot.create(:document, entity: acme, owner: investor, name: "Q4 statement", user: fas_user("Priya"),
                                                  folder: acme.root_folder || Folder.find_by(entity: acme, level: 0))
end

When("the LP document is sent to Maggie") do
  @fas_lp_notification = DocumentNotifier.with(record: @fas_lp_document, entity_id: @fas_lp_document.entity_id,
                                               investor_id: @fas_lp_document.owner_id)
                                         .deliver(fas_user("Maggie"), enqueue_job: false).notifications.first
end

Then("the LP document email to Maggie is not sent") do
  expect(@fas_lp_notification.email_enabled).to be false
end

# ── ⑥ the link ───────────────────────────────────────────────────────────────

When("{string} answers {string} with the workflow email link") do |name, state|
  token = WorkflowMagicLinkGenerate.call(actor_id: fas_user(name).id, instance_id: @fas_instance.id,
                                         step_position: @fas_instance.current_step_position)[:token]
  session = ActionDispatch::Integration::Session.new(Rails.application)
  session.post("/workflow_magic_links/#{token}/submit", params: { state: })
  @fas_link_status = session.response.status
end

Then("the link is refused and no response is recorded for {string}") do |name|
  expect(@fas_link_status).to eq(422)
  expect(@fas_instance.workflow_actor_responses.where(actor_id: fas_user(name).id)).to be_empty
end

Then("a response {string} is recorded for {string}") do |state, name|
  expect(@fas_instance.workflow_actor_responses.where(actor_id: fas_user(name).id).pluck(:state)).to eq([state])
end

When("{string} opens {string} from the email link") do |name, call|
  fas_request(name, :get, "/capital_calls/#{fas_call(call).id}")
end

Then("the Access Denied page tells them {string}") do |text|
  expect("#{@fas_flash} #{fas_page_text}").to include(text)
end

When("{string} switches to {string} from the Access Denied page") do |name, firm|
  fas_request(name, :post, "/investor_advisors/switch",
              params: { id: fas_grant(name, firm).id, return_to: "/capital_calls/#{fas_call('Acme Capital Call #7').id}" })
end

When("{string} approves the call {string} directly") do |name, call|
  fas_request(name, :post, "/capital_calls/#{fas_call(call).id}/approve")
end

Then("{string} is now approved") do |call|
  expect(fas_call(call).approved).to be true
end

Then("{string} is still unapproved") do |call|
  expect(fas_call(call).approved).to be false
end

# ── advisor kind labels (features/advisor/advisor_kind_labels.feature) ─────────

Given("{string} also acts as an investor at {string}") do |name, firm|
  grant = fas_grant(name, firm)
  grant.update_columns(allowed_roles: (Array(grant.allowed_roles).map(&:to_s) + ["investor"]).uniq)
end

When("{string} opens the Advisors list") do |name|
  fas_request(name, :get, "/investor_advisors")
end

Then("the Advisors list shows {string} as {string}") do |full_name, kind|
  row = Capybara.string(@fas_page).all("#investor_advisors tbody tr").find { |tr| tr.text.include?(full_name) }
  expect(row).to be_present, "no row for #{full_name}"
  expect(row.find(".advisor-kind-badge").text.squish).to eq(kind)
end

Then("the Advisors page offers {string}") do |label|
  expect(Capybara.string(@fas_page).find("#new_investor_advisor_btn").text.squish).to eq(label)
end

Then("Bob's Acme grant has the health check warning {string}") do |summary|
  expect(fas_grant("Bob", "Acme Ventures").setup_issues.pluck(:summary)).to include(summary)
end

When("{string} opens the edit form for {string}'s Acme grant") do |name, advisor|
  fas_request(name, :get, "/investor_advisors/#{fas_grant(advisor, 'Acme Ventures').id}/edit")
end

Then("the form title starts with {string}") do |title|
  expect(fas_page_text).to include(title)
end
