# frozen_string_literal: true

# Steps for features/security/audit_trail_client_scope.feature
# (openspec/changes/fix-audit-trail-client-scope, report Verification table H1–H4, E1–E6, X1–X6).
#
# Reused from elsewhere: login.rb log_in (Warden sign-in + visit "/"), common.rb "I should see {string}".
#
# Every change is made the way the app makes it: a real save inside Audited.audit_class.as_user(...),
# so the `audited` gem writes the row (and, after the fix, stamps its owner). Rows the app can't make
# any more — old rows of records that are long gone — are written as Audit rows directly (E4, E6).

module AuditTrailClientScopeHelpers
  # Ids of records that no longer exist. Far above anything a scenario creates.
  GONE_ACCOUNT_ENTRY_ID = 987_654_321
  GONE_REMITTANCE_ID = 987_654_322
  GONE_KPI_ID = 987_654_323

  # @return [Hash{String=>Entity}] firms by name, for this scenario
  def audit_firms
    @audit_firms ||= {}
  end

  # @return [Hash{String=>User}] people by first name, for this scenario
  def audit_people
    @audit_people ||= {}
  end

  # @return [Hash{String=>CapitalCommitment}] one commitment per firm name
  def audit_commitments
    @audit_commitments ||= {}
  end

  # A firm with a fund and an investor, created by a seeding job (no user) so its own setup rows
  # carry no colleague's name.
  def create_audit_firm(name, entity_type: "Investment Fund")
    Audited.audit_class.as_user("ScenarioSetup") do
      entity = FactoryBot.create(:entity, name:, entity_type:)
      FactoryBot.create(:fund, entity:, name: "#{name} Fund")
      Investor.create!(entity_id: entity.id, investor_name: "#{name} LP",
                       primary_email: "lp@#{name.parameterize}.example.com", category: "Investor")
      audit_firms[name] = entity
    end
  end

  def audit_user(first_name, entity, admin: false)
    user = FactoryBot.create(:user, entity:, first_name:)
    admin ? user.add_role(:company_admin) : user.remove_role(:company_admin)
    audit_people[first_name] = user.reload
  end

  # @return [Hash{String=>Array<Integer>}] the audit ids each Given wrote, by the marker it wrote
  def audit_changes
    @audit_changes ||= {}
  end

  # The audit row the change just wrote: the newest row of that record. Remembered by its marker, so
  # side-effect rows (a fund rename also renames its folders, from a callback with no user) never
  # stand in for the change the scenario made.
  def remember_change(marker, record)
    audit_changes[marker] = [Audit.where(auditable_type: record.class.polymorphic_name, auditable_id: record.id).maximum(:id)]
  end

  def audits_noting(marker)
    audit_changes.fetch(marker) { raise "No Given step wrote the change #{marker.inspect}" }
  end

  # A listed audit row carries its change details in a row whose id starts with audit-changes-<id>-
  # (layouts/_audit_event_row.html.erb), so ids identify exactly which changes the screen lists.
  def listed_audit_ids
    page.all("tr.audit-trail-detail-row[id^='audit-changes-']", visible: :all)
        .map { |row| row[:id][/\Aaudit-changes-(\d+)-/, 1].to_i }
  end

  # Every page of the list, then back on the first page (where the Download button is pressed)
  def listed_audit_ids_on_every_page
    first_page = current_url
    ids = listed_audit_ids
    while (next_link = first("li.page-item.next:not(.disabled) a", minimum: 0))
      next_link.click
      ids += listed_audit_ids
    end
    visit(first_page)
    ids
  end

  def audit_marker_list(csv)
    csv.split(",").map(&:strip)
  end

  # The newest "Audit Download" email's Excel, as the set of audit ids it carries (column "Id")
  def emailed_audit_ids
    mail = ActionMailer::Base.deliveries.rfind { |m| m.subject == "Audit Download" }
    expect(mail).to be_present, "No Audit Download email was sent"
    attachment = mail.attachments.find { |a| a.filename == "audits.xlsx" }
    file = Tempfile.new(["audits", ".xlsx"])
    file.binmode
    file.write(attachment.decoded)
    file.close
    sheet = Roo::Excelx.new(file.path).sheet(0)
    ids = (2..sheet.last_row.to_i).map { |row| sheet.cell(row, 1).to_i }.uniq
    file.unlink
    ids
  end

  # Old rows predate the owner column: blank it, the way every row looked before the migration
  def remove_audit_owner(ids)
    Audit.where(id: ids).update_all(entity_id: nil) if Audit.column_names.include?("entity_id")
  end

  # rake audits:backfill_entity_id as the operator runs it after the deploy, with its printed output.
  # execute: false is the dry-run check; true is EXECUTE=1, which fills the rows.
  def run_backfill_rake(execute:)
    Rails.application.load_tasks unless Rake::Task.task_defined?("audits:backfill_entity_id")
    task = Rake::Task["audits:backfill_entity_id"]
    task.reenable
    output = StringIO.new
    original = $stdout
    previous = ENV.fetch("EXECUTE", nil)
    $stdout = output
    begin
      ENV["EXECUTE"] = execute ? "1" : nil
      task.invoke
    ensure
      $stdout = original
      ENV["EXECUTE"] = previous
    end
    output.string
  end
end
World(AuditTrailClientScopeHelpers)

# ---- Firms and people ---------------------------------------------------------------------------

Given("the audit-scope firms {string} and {string} exist") do |first, second|
  create_audit_firm(first)
  create_audit_firm(second)
end

Given("the group {string} has the child firms {string} and {string}") do |group, first, second|
  group_entity = create_audit_firm(group, entity_type: "Group Company")
  [first, second].each { |name| audit_firms.fetch(name).update_columns(parent_entity_id: group_entity.id) }
end

Given("{string} is a company admin of {string} for the audit trail") do |first_name, firm|
  audit_user(first_name, audit_firms.fetch(firm), admin: true)
end

Given("{string} is a user of {string} for the audit trail") do |first_name, firm|
  audit_user(first_name, audit_firms.fetch(firm))
end

Given("{string} is a CapHive support user mapped to {string} for the audit trail") do |first_name, firm|
  staff = create_audit_firm("CapHive Staff")
  user = audit_user(first_name, staff)
  user.add_role(:support)
  client = audit_firms.fetch(firm)
  # The mapping is enabled AND the client has support switched on: BaseScope#resolve_admin's rule
  client.permissions.set(:enable_support)
  client.save!
  SupportClientMapping.insert!({ user_id: user.id, entity_id: client.id, enabled: true, end_date: Time.zone.tomorrow,
                                 created_at: Time.current, updated_at: Time.current })
  audit_people[first_name] = user.reload
end

Given("I am signed in as {string} for the audit trail") do |first_name|
  @user = audit_people.fetch(first_name).reload
  log_in(@user)
end

# ---- Changes, made the way the app makes them ----------------------------------------------------

Given("{string} has a commitment for the audit trail") do |firm|
  entity = audit_firms.fetch(firm)
  Audited.audit_class.as_user("ScenarioSetup") do
    audit_commitments[firm] = FactoryBot.create(:capital_commitment, fund: Fund.find_by!(entity_id: entity.id),
                                                                     entity:, investor: Investor.find_by!(entity_id: entity.id),
                                                                     notes: "Opening note")
  end
end

Given("{string} changes the {string} commitment's notes to {string}") do |first_name, firm, notes|
  commitment = audit_commitments.fetch(firm)
  Audited.audit_class.as_user(audit_people.fetch(first_name)) { commitment.update!(notes:) }
  remember_change(notes, commitment)
end

# H1 — the LP is a user of the investor's own firm, never an employee of the fund's firm
Given("an LP user changes the {string} commitment's notes to {string}") do |firm, notes|
  commitment = audit_commitments.fetch(firm)
  lp = FactoryBot.create(:user, entity: commitment.investor.investor_entity, first_name: "Lata")
  Audited.audit_class.as_user(lp) { commitment.update!(notes:) }
  remember_change(notes, commitment)
end

# H1 — a job records no user, only its name (as ChangeFundCurrencyJob does)
Given("a background job changes the {string} commitment's notes to {string}") do |firm, notes|
  commitment = audit_commitments.fetch(firm)
  Audited.audit_class.as_user("AllocationJob") { commitment.update!(notes:) }
  remember_change(notes, commitment)
end

Given("{string} renames the {string} fund to {string}") do |first_name, firm, name|
  fund = Fund.find_by!(entity_id: audit_firms.fetch(firm).id)
  Audited.audit_class.as_user(audit_people.fetch(first_name)) { fund.update!(name:) }
  remember_change(name, fund)
end

Given("{string} renames the {string} investor to {string}") do |first_name, firm, name|
  investor = Investor.find_by!(entity_id: audit_firms.fetch(firm).id)
  Audited.audit_class.as_user(audit_people.fetch(first_name)) { investor.update!(investor_name: name) }
  remember_change(name, investor)
end

# E2 — support signed in for the client is recorded as itself (Audited.current_user_method =
# :current_user_or_support_user), and is not one of the client's employees
Given("CapHive support changes the {string} firm's name to {string}") do |firm, name|
  support = FactoryBot.create(:user, entity: create_audit_firm("CapHive Support Desk"), first_name: "Sona")
  support.add_role(:support)
  entity = audit_firms.fetch(firm)
  Audited.audit_class.as_user(support) { entity.update!(name:) }
  remember_change(name, entity)
end

# E1 — the group's own row (its name) is owned by the group itself
Given("{string} renames the firm {string} to {string}") do |first_name, firm, name|
  entity = audit_firms.fetch(firm)
  Audited.audit_class.as_user(audit_people.fetch(first_name)) { entity.update!(name:) }
  remember_change(name, entity)
end

# E8 — an advisor: home firm recorded in advisor_entity_id, working in another client firm now
Given("the advisor {string} from {string} is working in {string}") do |first_name, home, firm|
  advisor = audit_user(first_name, audit_firms.fetch(firm))
  advisor.update_columns(advisor_entity_id: audit_firms.fetch(home).id)
  audit_people[first_name] = advisor.reload
end

Given("{string} has an old profile change with no owner, noting {string}") do |first_name, marker|
  user = audit_people.fetch(first_name)
  id = Audit.create!(auditable: user, action: "update", username: "ScenarioSetup",
                     audited_changes: { "first_name" => [user.first_name, marker] }).id
  audit_changes[marker] = [id]
  remove_audit_owner([id])
end

# E3 — investors arrive by import: the create row has no user
Given("an import job creates the investor {string} in {string}") do |name, firm|
  Audited.audit_class.as_user("ImportInvestorJob") do
    @imported_investor = Investor.create!(entity_id: audit_firms.fetch(firm).id, investor_name: name,
                                          primary_email: "imported@#{name.parameterize}.example.com", category: "Investor")
  end
end

Given("{string} deletes the investor {string}") do |first_name, name|
  # Investor#update_name_defunct renames it on delete, so it is found by the id the import gave it
  investor = Investor.find(@imported_investor.id)
  expect(investor.investor_name).to eq(name)
  Audited.audit_class.as_user(audit_people.fetch(first_name)) { investor.destroy! }
end

# X1–X4 — Asha is an advisor: she works in Blue Peak, edits its commitment, then switches to Golden
# Angels. InvestorAdvisor#switch saves the user's entity the same way (user.entity = …; save!).
Given("the advisor {string} changed the {string} commitment's notes to {string} while working in {string}") do |first_name, firm, notes, working_in|
  advisor = audit_user(first_name, audit_firms.fetch(working_in))
  commitment = audit_commitments.fetch(firm)
  Audited.audit_class.as_user(advisor) { commitment.update!(notes:) }
  remember_change(notes, commitment)
end

Given("{string} has since switched to {string}") do |first_name, firm|
  advisor = audit_people.fetch(first_name)
  advisor.entity = audit_firms.fetch(firm)
  advisor.save!(validate: false)
end

# E5 — FAQ entries are CapHive's own, written by a super user
Given("a CapHive super user edits a FAQ entry to read {string}") do |answer|
  editor = FactoryBot.create(:user, entity: create_audit_firm("CapHive HQ"), first_name: "Siddharth")
  Audited.audit_class.as_user(editor) do
    entry = FaqEntry.create!(guide_key: GuideCatalog.guide_keys.first, faq_group: "how_to", status: "published",
                             audience: "signed_in", question: "Where is the audit trail?", answer: "Top menu.")
    entry.update!(answer:)
    remember_change(answer, entry)
  end
end

# ---- Old rows, as they were before the owner column (E4, E6) -------------------------------------

Given("{string} has an old create record of a ledger entry that no longer exists, noting {string}") do |firm, marker|
  # The entry was replaced by an allocation rerun; its create row still holds its top-level entity_id
  @old_audit_ids = Array(@old_audit_ids)
  # json_fields' nested entity_id is indented in the YAML and must not be read as the owner
  @old_audit_ids << Audit.create!(auditable_type: "AccountEntry", auditable_id: AuditTrailClientScopeHelpers::GONE_ACCOUNT_ENTRY_ID,
                                  action: "create", username: "AllocationJob",
                                  audited_changes: { "json_fields" => { "entity_id" => 1 }, "name" => marker,
                                                     "entity_id" => audit_firms.fetch(firm).id }).id
  audit_changes[marker] = [@old_audit_ids.last]
end

Given("{string} has an old change of a remittance that no longer exists, noting {string}, whose create record names the firm") do |firm, marker|
  # The update row holds only the changed field; its create row of the same record holds the owner
  @old_audit_ids = Array(@old_audit_ids)
  @old_audit_ids << Audit.create!(auditable_type: "CapitalRemittance", auditable_id: AuditTrailClientScopeHelpers::GONE_REMITTANCE_ID,
                                  action: "create", username: "CapitalCallJob", version: 1,
                                  audited_changes: { "entity_id" => audit_firms.fetch(firm).id, "notes" => "First remittance note" }).id
  @old_audit_ids << Audit.create!(auditable_type: "CapitalRemittance", auditable_id: AuditTrailClientScopeHelpers::GONE_REMITTANCE_ID,
                                  action: "update", username: "CapitalCallJob", version: 2,
                                  audited_changes: { "notes" => ["First remittance note", marker] }).id
  audit_changes[marker] = [@old_audit_ids.last]
end

# E7 — the model class is gone from the code; its create row still names the firm
Given("{string} has an old create record of a removed {string} model, noting {string}") do |firm, type, marker|
  expect(type.safe_constantize).to be_nil, "#{type} is still a class; pick a removed model"
  id = Audit.create!(auditable_type: type, auditable_id: 987_654_324, action: "create", username: "ScenarioSetup",
                     audited_changes: { "entity_id" => audit_firms.fetch(firm).id, "quantity" => 100, "notes" => marker }).id
  audit_changes[marker] = [id]
  remove_audit_owner([id])
end

Given("none of those old changes has an owner yet") do
  # The live commitment's rows too: every row written before the deploy has no owner
  ids = @old_audit_ids + Audit.where(auditable: audit_commitments.values).pluck(:id)
  remove_audit_owner(ids)
end

Given("{string} has an old change of a KPI that no longer exists, noting {string}") do |first_name, marker|
  # Kpi audits never recorded entity_id, and the KPI is hard-deleted: nothing names the owner
  id = Audit.create!(auditable_type: "Kpi", auditable_id: AuditTrailClientScopeHelpers::GONE_KPI_ID, action: "update",
                     user: audit_people.fetch(first_name), audited_changes: { "value" => ["10", marker] }).id
  audit_changes[marker] = [id]
  remove_audit_owner([id])
end

# The post-deploy step backfill-run: the operator runs the rake task with EXECUTE=1
Given("the audit owner backfill has been run after the deploy") do
  run_backfill_rake(execute: true)
end

# ---- Screens ------------------------------------------------------------------------------------

When("I open the Audit Trail from the top menu") do
  # Top menu → Audit Trail (modernize/_company_menus.html.erb)
  find("a[href='#{audits_path(filter: true)}']", match: :first, visible: :all).click
end

When("I open the Audit Trail of the {string} commitment") do |firm|
  # The one-record URL a record's Audit Trail link opens
  visit(audits_path(auditable_type: "CapitalCommitment", auditable_id: audit_commitments.fetch(firm).id))
end

When("I open the Audit Trail filtered to the {string} commitment's id") do |firm|
  visit(audits_path(q: { auditable_type_eq: "CapitalCommitment", auditable_id_eq: audit_commitments.fetch(firm).id }))
end

When("I press Download on the Audit Trail") do
  ActionMailer::Base.deliveries.clear
  # The download holds the whole list (up to 1000 rows), the screen 20 a page: read every page first
  @listed_before_download = listed_audit_ids_on_every_page
  # The list's own Download button (the menu also has a "Download Audit Trail" link to the list)
  find("a[href*='/audits.xlsx']", match: :first).click
end

When("I open the deleted investors and press Audit Trail on {string}") do |name|
  visit(show_deleted_investors_path)
  within(:xpath, "//tr[contains(., #{name.inspect})]") { click_link("Audit Trail") }
end

When("I open Admin → Audits, newest first") do
  visit("/admin/audited/audits?audited__audit[order]=id&audited__audit[direction]=desc")
end

When("I open the admin page of the audit {string}") do |marker|
  visit("/admin/audited/audits/#{audits_noting(marker).first}")
end

# ---- What the screens show ----------------------------------------------------------------------

Then("the Audit Trail lists the changes {string}") do |csv|
  # Every page: the list shows 20 rows a page
  listed = listed_audit_ids_on_every_page
  audit_marker_list(csv).each do |marker|
    expect(listed).to include(*audits_noting(marker)),
                      "#{marker.inspect} (audits #{audits_noting(marker)}) is not in the Audit Trail (listed: #{listed}).\n" \
                      "Audits: #{Audit.order(:id).pluck(:id, :auditable_type, :action, :user_id, :username).map(&:inspect).join("\n")}\n" \
                      "Signed in: #{@user.id} roles #{@user.roles.pluck(:name)} employees #{@user.entity.employees.pluck(:id)}"
  end
end

Then("the Audit Trail lists the changes {string} in that order") do |csv|
  # Every page: the list shows 20 rows a page
  listed = listed_audit_ids_on_every_page
  positions = audit_marker_list(csv).map do |marker|
    ids = audits_noting(marker)
    expect(listed).to include(*ids), "#{marker.inspect} is not in the Audit Trail"
    listed.index(ids.first)
  end
  expect(positions).to eq(positions.sort), "Changes are not newest first: #{csv} at positions #{positions}"
end

Then("the Audit Trail does not list the changes {string}") do |csv|
  # Every page: the list shows 20 rows a page
  listed = listed_audit_ids_on_every_page
  audit_marker_list(csv).each do |marker|
    expect(listed & audits_noting(marker)).to be_empty, "#{marker.inspect} is listed but must not be"
  end
end

Then("the Audit Trail is empty") do
  expect(page).to have_content("No audit records found.")
  expect(listed_audit_ids).to be_empty
end

Then("the Audit Trail lists the create and the delete of {string}") do |_name|
  investor = Investor.with_deleted.find(@imported_investor.id)
  rows = Audit.where(auditable_type: "Investor", auditable_id: investor.id)
  expect(rows.pluck(:action)).to include("create", "destroy")
  expect(listed_audit_ids).to include(*rows.pluck(:id))
end

Then("the emailed audit Excel holds exactly the changes the Audit Trail listed") do
  expect(@listed_before_download).not_to be_empty
  expect(emailed_audit_ids).to match_array(@listed_before_download)
end

Then("the emailed audit Excel holds no changes of the {string} commitment") do |firm|
  theirs = Audit.where(auditable: audit_commitments.fetch(firm)).pluck(:id)
  expect(emailed_audit_ids & theirs).to be_empty
end

Then("the emailed audit Excel holds no change {string}") do |marker|
  expect(emailed_audit_ids & audits_noting(marker)).to be_empty
end

Then("the admin audit list shows the change {string}") do |marker|
  audits_noting(marker).each { |id| expect(page).to have_css("a[href='/admin/audited/audits/#{id}']", visible: :all) }
end

Then("the admin audit list does not show the change {string}") do |marker|
  audits_noting(marker).each { |id| expect(page).to have_no_css("a[href='/admin/audited/audits/#{id}']", visible: :all) }
end

Then("the page does not show the change {string}") do |marker|
  expect(page).to have_no_content(marker)
end

Then("the backfill check reports {int} left for {string}") do |count, csv|
  output = run_backfill_rake(execute: false)
  audit_marker_list(csv).each do |type|
    expect(output).to match(/^#{Regexp.escape(type)}: #{count} left$/), "Expected '#{type}: #{count} left' in:\n#{output}"
  end
end
