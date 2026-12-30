# Steps for features/funds/commitments/advisor_prospect_notice.feature. The advisor's screens are driven by the steps of
# advisor_replaces_rm_steps.rb and advisor_onboarding_steps.rb; ni_employee is from eoi_new_interest_steps.rb.

PROSPECT_NOTICES = %w[NewInterestNotifier::Notification AdvisorProspectNotifier::Notification].freeze

Given('the firm employs {string} tagged {string}, {string} tagged {string} and {string} tagged {string}, who has left') do |first, first_tag, second, second_tag, gone, gone_tag|
  ni_employee(first, tags: first_tag)
  ni_employee(second, tags: second_tag)
  ni_employee(gone, tags: gone_tag, active: false)
  @ni_staff["the admin"] = @admin
end

Given('the sale {string} notifies {string} of its interests') do |sale, name|
  @advisor_owners.fetch(sale).update!(notification_employee_ids: [@ni_staff.fetch(name).id])
end

Given('an ordinary investor {string} of the firm') { |name| (@lps ||= {}) && spv_lp(name) }

Given('the notice to staff fails') do
  [NewInterestNotifier, AdvisorProspectNotifier].each { |notifier| allow(notifier).to receive(:with).and_raise(StandardError, "notifier down") }
end

When('the admin adds {string} to the deal {string} on the deal investor form') do |investor, deal|
  Capybara.reset_sessions!
  log_in(@admin)
  visit(new_deal_investor_path('deal_investor[deal_id]': @advisor_owners.fetch(deal).id, 'deal_investor[entity_id]': @entity.id))
  expect(page).to have_css("#deal_investor_investor_id", visible: :all)
  # The list is a select2, which hides the real select
  page.execute_script("jQuery('#deal_investor_investor_id').val('#{@lps.fetch(investor)[:investor].id}').trigger('change')")
  click_on("Save")
  eventually { expect(DealInvestor.exists?(investor: @lps.fetch(investor)[:investor], deal: @advisor_owners.fetch(deal))).to be(true) }
end

def prospect_mails(user, name)
  ActionMailer::Base.deliveries.select { |mail| mail.to.to_a.include?(user.email) && mail.subject.to_s.include?(name) }
end

Then('only {string} is/are told once of the prospect {string} in {string}') do |names, prospect, target|
  staff = names.split(", ").map { |name| @ni_staff.fetch(name) }
  notices = Noticed::Notification.where(type: PROSPECT_NOTICES)
  eventually { expect(notices.map(&:recipient_id)).to match_array(staff.map(&:id)) }
  # One email each, and it names the prospect, the record and the advisor
  staff.each do |user|
    eventually { expect(prospect_mails(user, prospect).size).to eq(1) }
    mail = prospect_mails(user, prospect).first
    expect(mail.subject).to match(/\ANew (interest|prospect) in #{target}: #{prospect}\z/)
    expect((mail.html_part || mail).body.decoded).to include("Sent by: #{@advisor.full_name}", prospect, target)
  end
  # The in-app notice opens the interest
  Capybara.reset_sessions!
  sr_sign_in(@admin)
  visit(notices.last.url)
  expect(page).to have_content(prospect)
end

Then('{string} has one email about the prospect {string}') do |name, prospect|
  expect(prospect_mails(@ni_staff.fetch(name), prospect).size).to eq(1)
end

Then('nobody at the firm is told of a prospect') do
  expect(Noticed::Notification.where(type: PROSPECT_NOTICES).count).to eq(0)
  expect(ActionMailer::Base.deliveries.map(&:subject).grep(/\ANew (prospect|interest) in/)).to be_empty
end
