# Accepted breaches, approvals and their notices — openspec/changes/compliance-trust-and-daily-use/business-rules.md
# (groups 1–3). Runs and morning jobs are called as their scheduler calls them; what a person does is done on the screen.
module ComplianceTrustWorld
  MIN_INVESTMENT = "Minimum investment per investor".freeze

  # Runs something as if at a time of the firm's day, whatever the scenario's own clock is
  def cmp_at(date, time = "10:00", &)
    travel_back
    travel_to(ActiveSupport::TimeZone[ComplianceWorld::IST].parse("#{date} #{time}"), &)
  end

  # An explanation asked by Arjun and approved by Rahul on a day, without the screens (they have scenarios of their own)
  def cmp_accept!(item, on, review_on)
    cmp_at(on) do
      submit = ComplianceRequestSubmit.call(user: cmp_user("Arjun"), kind: "explanation", target: item, reason: "Topping up next quarter",
                                            payload: { "review_on" => cmp_date(review_on).iso8601 })
      expect(submit.error).to be_nil
      decision = ComplianceRequestDecide.call(request: submit.request, decider: cmp_user("Rahul"), decision: "approve")
      expect(decision.success?).to be(true), decision[:error].to_s
    end
  end

  def cmp_request_for(kind)
    ComplianceRequest.where(kind:).order(:id).last
  end

  # A waiting request of one kind on Growth Fund I, made by a person
  def cmp_ask!(user, kind, target:, check_key: nil, payload: {}, reason: "Agreed with the investors")
    submit = ComplianceRequestSubmit.call(user: cmp_user(user), kind:, target:, check_key:, payload:, reason:)
    expect(submit.error).to be_nil
    submit.request
  end

  def cmp_mails_to(name)
    ActionMailer::Base.deliveries.select { |m| Array(m.to).include?(cmp_user(name).email) }
  end

  def cmp_last_digest_lines(name)
    Array(cmp_digests(cmp_user(name)).last&.params&.dig(:lines)).map { |l| l.is_a?(Hash) ? l.with_indifferent_access : { text: l } }
  end
end
World(ComplianceTrustWorld)

# ── Accepted breaches ───────────────────────────────────────────────────────────────────────
Given('{string} commits only ₹{float} cr to {string}') do |name, amount, fund_name|
  cmp_commit!(cmp_fund(fund_name), cmp_investor!(horizon, name), cr(amount.to_s))
end

Given('{string} changes their commitment to ₹{float} cr') do |name, amount|
  cents = cr(amount.to_s) * 100
  CapitalCommitment.where(investor_id: cmp_investor!(horizon, name).id).update_all(committed_amount_cents: cents, folio_committed_amount_cents: cents)
end

Given('{int} more investors commit only ₹{float} cr to {string}') do |count, amount, fund_name|
  cmp[:bulk] = (cmp[:bulk] || 0) + 1
  investors = cmp_investors_bulk!(horizon, "Small #{cmp[:bulk]}", count)
  cmp_commit_bulk!(cmp_fund(fund_name), investors.map { |i| [i.id, cr(amount.to_s), Date.new(2025, 6, 1)] })
end

Given('the {string} breach is accepted on {string} until {string}') do |check, on, review_on|
  cmp_accept!(cmp_item(check), on, review_on)
  # The item the "is not overdue" step looks at
  @item = cmp_item(check)
  expect(@item.status).to eq("explained")
end

# Accepted before review dates and accepted results were kept (E10)
Given('the {string} breach was accepted before review dates existed') do |check|
  cmp_item(check).update_columns(status: "explained", approved_figure: cmp_item(check).last_result.figure, approved_result_id: nil, review_on: nil)
end

When('the morning compliance job runs on {string}') do |date|
  cmp_at(date, "08:05") { ComplianceScheduleJob.perform_now }
end

Then('the {string} breach came back because {string}, fix by {string}') do |check, why, fix_by|
  item = cmp_item(check)
  expect(item.status).to eq("open")
  expect(item.reopened_text).to eq(why)
  expect(item.fix_by).to eq(cmp_date(fix_by))
end

Then('the {string} breach is still accepted') do |check|
  expect(cmp_item(check).status).to eq("explained")
end

Then('the {string} breach is open and has not been accepted') do |check|
  expect(cmp_item(check)).to have_attributes(open?: true, status: "open", reopened_reason: nil)
end

Then('{string} got {int} notice(s) containing {string}') do |name, count, text|
  events = Noticed::Event.where(type: "ComplianceNotifier").joins(:notifications)
                         .where(noticed_notifications: { recipient_type: "User", recipient_id: cmp_user(name).id })
  # A notice's own words, and the lines of a digest
  said = events.flat_map { |e| [e.params[:message].to_s] + Array(e.params[:lines]).map(&:to_s) }
  expect(said.count { |t| t.include?(text) }).to eq(count)
end

When('{string} is deleted from the fund') do |company|
  cmp[:investments].fetch(company).destroy!
end

Then('the {string} item is a breach of {string}') do |check, company|
  expect(cmp_item(check).last_result.working_hash["subject_label"]).to eq(company)
end

Then('the fund deadlines of {string} for {string} list only {string}') do |fund_name, name, checks|
  rows = FundDeadlines.new(cmp_user(name), fund_ids: [cmp_fund(fund_name).id]).between(Date.new(2026, 11, 1), Date.new(2027, 12, 31))
  items = rows.select { |r| r.kind == :register_item }
  expect(items.map { |r| r.record.check_name }).to match_array(checks.split(", "))
end

# ── On the screen ───────────────────────────────────────────────────────────────────────────
When('I open the item {string}') do |check|
  visit compliance_register_item_path(cmp_item(check))
end

When('I ask for an explanation until {string} because {string}') do |review_on, reason|
  find_by_id("register_item_explain_btn").click
  within("#explainItemModal") do
    # The hidden ISO input is what the form sends (ApplicationHelper#date_field_tag). Set directly, so the browser's own
    # date limits don't stop it and the server's rule is what is tested
    page.execute_script("document.querySelector('#explainItemModal input[data-locale-date-target=\"hidden\"]').value = '#{(Time.zone.today + review_on.to_i.days).iso8601}'") if review_on.present?
    fill_in "Reason", with: reason
    click_button "Send for approval"
  end
end

Then('the register card {string} reads {int}') do |label, count|
  expect(page).to have_css("#register_grid_stats", text: /#{count}\s*#{Regexp.escape(label)}/)
end

When('I open the register pill {string}') do |label|
  visit compliance_register_items_path unless page.has_css?("#register_tabs", wait: 0)
  find("#register_tabs .nav-link", text: label, exact_text: false).click
end

When('I open Compliance home') do
  visit compliance_home_path
end

Then('the Register pill counts {int}') do |count|
  expect(page).to have_css("#section_count_register", text: /\A#{count}\z/)
end

# ── Approvals ───────────────────────────────────────────────────────────────────────────────
Given('{string} asked for each of the six kinds of change') do |user|
  fund_pack = cmp_fund_pack("Horizon Growth Fund I")
  soon = cmp_publish_sebi_version(Time.zone.today.iso8601, (Time.zone.today + 30).iso8601, "all", early: true)
  cmp_ask!(user, "explanation", target: cmp_item("Single-investee concentration"), payload: { "review_on" => (Time.zone.today + 90).iso8601 })
  cmp_ask!(user, "override", target: fund_pack, check_key: "sebi_concentration_cat12", payload: { "limit" => 20 })
  cmp_ask!(user, "disable", target: fund_pack, check_key: "sebi_investor_count")
  cmp_ask!(user, "detach", target: fund_pack)
  cmp_ask!(user, "classification", target: fund_pack, payload: { "classification" => "Category III" })
  cmp_ask!(user, "early_adoption", target: fund_pack, payload: { "version_id" => (soon || CompliancePackVersion.order(:id).last).id })
end

Given('{string} asked to change the limit of {string} on {string} to {int}') do |user, check, fund_name, value|
  cmp_ask!(user, "override", target: cmp_fund_pack(fund_name), check_key: cmp_check_key(check, fund_name), payload: { "limit" => value })
end

Given('{string} asked to detach the SEBI pack from {string}') do |user, fund_name|
  cmp_ask!(user, "detach", target: cmp_fund_pack(fund_name))
end

Given('{string} asked to classify {string} as {string}') do |user, fund_name, classification|
  cmp_ask!(user, "classification", target: cmp_fund_pack(fund_name), payload: { "classification" => classification })
end

Given('{string} asked to accept the {string} breach') do |user, check|
  cmp_ask!(user, "explanation", target: cmp_item(check), payload: { "review_on" => (Time.zone.today + 90).iso8601 })
end

When('I open Approvals') do
  visit compliance_requests_path
  expect(page).to have_css("#approvals_waiting, #approvals-waiting-tab", wait: 10)
end

Then('Approvals lists {string}') do |kinds|
  expect(page).to have_css("#approvals_waiting tbody tr", count: kinds.split(", ").size)
  expect(all("#approvals_waiting tbody tr td:first-child .badge").map { |b| b.text.strip }).to eq(kinds.split(", "))
end

When('I review the {string} request') do |kind|
  request = cmp_request_for(ComplianceRequest::KIND_LABELS.key(kind))
  find_by_id("review_request_#{request.id}").click
  expect(page).to have_css("#request_change")
end

When('I open the {string} request by its link') do |kind|
  visit compliance_request_path(cmp_request_for(ComplianceRequest::KIND_LABELS.key(kind)))
end

Then('the review shows {string}') do |text|
  expect(page).to have_css("#request_change, #request_effect, #self_approval_note, #request_waiting", text:)
end

When('I approve it') do
  find_by_id("approve_request_btn").click
end

When('I reject it because {string}') do |reason|
  fill_in "note", with: reason
  find_by_id("reject_request_btn").click
end

Then('Approvals says {string}') do |text|
  expect(page).to have_text(text)
end

Then('the review is refused with {string}') do |text|
  expect(page).to have_css("#decide_error", text:)
end

Then('there is nothing for me to approve') do
  expect(page).to have_css("#request_waiting")
  expect(page).to have_no_css("#approve_request_btn")
end

Then('the {string} request is {string}') do |kind, status|
  expect(cmp_request_for(ComplianceRequest::KIND_LABELS.key(kind)).status).to eq(status)
end

Then('{string} runs {string} at a limit of {int}') do |fund_name, check, limit|
  cmp_run!(fund_name, Time.zone.today.iso8601)
  expect(cmp_latest(fund_name, cmp_check_key(check, fund_name)).limit_value).to eq(limit)
end

Then('{string} still carries the SEBI pack') do |fund_name|
  expect(cmp_fund_pack(fund_name)).to be_active
end

When('I open my notice {string}') do |text|
  notice = Noticed::Notification.where(recipient_type: "User", recipient_id: @me.id).order(:id).detect { |n| n.message.to_s.include?(text) }
  visit notice.url
end

# The same decision sent again by a page left open, or a double click
When('I send the approval of the {string} request again') do |kind|
  browser_submit :patch, approve_compliance_request_path(cmp_request_for(ComplianceRequest::KIND_LABELS.key(kind)))
end

When('{string} is the only approver of Horizon') do |name|
  cmp[:users].each_value { |u| u.update_columns(active: false) if u.entity_id == horizon.id && u.id != cmp_user(name).id && ComplianceAccess.approver?(u) }
end

When('I ask for the classification {string} by a direct request') do |classification|
  browser_submit :post, compliance_requests_path, { compliance_request: { kind: "classification", target_type: "FundCompliancePack",
                                                                          target_id: cmp_fund_pack("Horizon Growth Fund I").id, reason: "Trying another class",
                                                                          payload: { classification: } } }
end

# ── Digest ──────────────────────────────────────────────────────────────────────────────────
Then("{string}'s digest has the line {string} under {string}") do |name, text, fund_name|
  line = cmp_last_digest_lines(name).detect { |l| l[:text].include?(text) }
  expect(line).to be_present, "lines: #{cmp_last_digest_lines(name).pluck(:text)}"
  expect(line[:fund]).to eq(fund_name)
  @digest_line = line
end

Then("{string}'s digest has no line about {string}") do |name, text|
  expect(cmp_last_digest_lines(name).map { |l| "#{l[:fund]} #{l[:text]}" }.join("\n")).not_to include(text)
end

Then("the email to {string} links that line to its record") do |name|
  html = cmp_mails_to(name).last.html_part&.decoded || cmp_mails_to(name).last.body.decoded
  link = Nokogiri::HTML(html).css("li a").detect { |a| a.text.include?(@digest_line[:text]) }
  expect(link["href"]).to end_with(@digest_line[:path])
end

Then("the email to {string} has the headings {string}") do |name, headings|
  html = cmp_mails_to(name).last.html_part&.decoded || cmp_mails_to(name).last.body.decoded
  headings.split(", ").each { |h| expect(html).to include(h) }
end

When('a digest with plain-text lines from before links is emailed to {string}') do |name|
  ActionMailer::Base.deliveries.clear
  ComplianceNotifier.with(record: cmp_user(name), entity_id: horizon.id, kind: "digest", message: "1 new breach", lines: ["New breach: Acme"],
                          as_of: Time.zone.today.iso8601).deliver(cmp_user(name))
end

Then('the email to {string} shows {string} without a link') do |name, text|
  html = Nokogiri::HTML(cmp_mails_to(name).last.html_part&.decoded || cmp_mails_to(name).last.body.decoded)
  expect(html.css("li").map(&:text).join).to include(text)
  expect(html.css("li a")).to be_empty
end

Given("{string} also gets the digest but sees only {string} and {string}") do |name, *fund_names|
  step %(Horizon has tagged "#{name}" for the compliance digest)
  expect(ComplianceAccess.fund_ids(cmp_user(name))).to match_array(fund_names.map { |f| cmp_fund(f).id })
end

Then('the {string} request is decided on its page as {string}') do |_kind, text|
  expect(page).to have_css("#request_decision", text:)
end

Given('{string} can also ask for changes') do |name|
  user = cmp_user(name)
  user.extended_permissions.set(:compliance_edit)
  user.save!
end
