# Steps for features/funds/portfolio/eoi_new_interest.feature. The opportunity and the LP come from the H19 steps
# (security_h8_h11_h14_h15_h19_steps.rb), sending an interest from eoi_closing_steps.rb.

def ni_employee(name, tags: nil, active: true)
  user = FactoryBot.create(:user, entity: @entity, first_name: name)
  user.add_role(:employee)
  user.update_columns(curr_role: "employee", tag_list: tags, active:)
  (@ni_staff ||= { "Ira" => @user })[name] = user
end

Given('the firm also employs {string} tagged {string}, {string} tagged {string} and {string}, who has left') do |first, first_tag, second, second_tag, gone|
  ni_employee(first, tags: first_tag)
  ni_employee(second, tags: second_tag)
  ni_employee(gone, tags: "IO", active: false)
end

Given('{string} is no longer tagged') do |name|
  @ni_staff.fetch(name).update_columns(tag_list: nil)
end

def ni_notifications
  Noticed::Notification.where(type: "NewInterestNotifier::Notification")
end

Then('only {string} is/are told of the new interest of {string} in {string}') do |names, investor, company|
  staff = names.split(", ").map { |name| @ni_staff.fetch(name) }
  eventually { expect(ni_notifications.map(&:recipient_id)).to match_array(staff.map(&:id)) }
  expect(ni_notifications.map(&:message).uniq).to eq(["New interest from #{investor}: #{company}"])
  # The email goes to the same people
  eventually do
    mails = ActionMailer::Base.deliveries.select { |mail| mail.subject == "New interest in #{company}: #{investor}" }
    expect(mails.flat_map(&:to)).to match_array(staff.map(&:email))
  end
end

Then('{string} sees the new interest in her notifications and it opens the EOI') do |name|
  # The page opens an EOI to staff who may see opportunities
  @ni_staff.fetch(name).add_role(:company_admin)
  sr_sign_in(@ni_staff.fetch(name))
  visit(notifications_path)
  expect(page).to have_content("New interest in Alpha IO: Patel Family")
  visit(ni_notifications.last.url)
  expect(page).to have_content("Patel Family")
  expect(page).to have_content("Alpha IO")
end

Then('nobody is told of a new interest') do
  expect(ExpressionOfInterest.count).to eq(1)
  expect(ni_notifications.count).to eq(0)
end
