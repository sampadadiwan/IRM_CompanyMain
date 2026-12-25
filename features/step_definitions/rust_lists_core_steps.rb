# Steps of features/rust_lists for the core lists: stakeholders, their users and KYCs, the firm's users, documents, notes, tasks, task templates,
# reminders, reports, quick links, favorites, notifications and access rights. Data goes in here; every When goes through the page.
# Reuses rust_list_steps.rb, the grid_columns_* steps, favorites_steps.rb and "I open the {string} page".

module RustListsCoreSteps
  # A stakeholder of the firm (or of another one): each has a company of its own behind it
  def rlc_stakeholder(name, entity: @entity, **)
    investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Co")
    FactoryBot.create(:investor, entity:, investor_entity:, investor_name: name, **)
  end

  def rlc_other_firm
    @rlc_other_firm ||= FactoryBot.create(:entity, entity_type: "Investment Fund", name: "Someone Elses Firm")
  end

  # "Asha Rao" to the user of the firm by that name, made on first use as a plain employee
  def rlc_user(full_name, entity: @entity)
    first_name, last_name = full_name.split(" ", 2)
    User.find_by(entity:, first_name:, last_name:) || FactoryBot.create(:user, entity:, first_name:, last_name:)
  end

  # A date cell of the tables below: "today", or days from today ("-3", "5")
  def rlc_date(text) = Time.zone.today + (text == "today" ? 0 : text.to_i)

  def rlc_row(table_id, name) = find("table##{table_id} tbody tr", text: name)

  # What an open menu offers, in order
  def rlc_menu_items(menu)
    menu.all(".dropdown-item", wait: 0).map { |item| item.text.squish }.reject(&:empty?)
  end

  def rlc_other_user = @rlc_other_user ||= FactoryBot.create(:user, entity: rlc_other_firm)
end
World(RustListsCoreSteps)

# --- Data --------------------------------------------------------------------------------------------------------

Given("the core lists have these stakeholders:") do |table|
  table.hashes.each { |row| rlc_stakeholder(row["name"], category: row["category"], city: row["city"], tag_list: row["tags"].presence) }
end

Given("the core lists have {int} more stakeholders") do |count|
  count.times { |i| rlc_stakeholder("Extra Stakeholder #{i + 1}") }
end

Given("another firm has the core stakeholder {string}") do |name|
  rlc_stakeholder(name, entity: rlc_other_firm)
end

# As the stakeholder's own Access tab saves it: this employee, these permissions
Given("I was given {string} access to the stakeholder {string}") do |permissions, name|
  AccessRight.create!(entity: @entity, owner: Investor.find_by!(entity: @entity, investor_name: name), user_id: @user.id, notify: false,
                      permissions: rl_list(permissions).map(&:to_sym))
end

Given("the core lists have these stakeholder users:") do |table|
  table.hashes.each do |row|
    FactoryBot.create(:investor_access, entity: @entity, investor: Investor.find_by!(entity: @entity, investor_name: row["stakeholder"]),
                                        first_name: row["first name"], last_name: row["last name"], email: row["email"], cc: nil,
                                        approved: row["approved"] == "yes", granter: @user)
  end
end

Given("the core lists have {int} more stakeholder users") do |count|
  investor = Investor.where(entity: @entity).first
  count.times { FactoryBot.create(:investor_access, entity: @entity, investor:, granter: @user) }
end

Given("another firm's stakeholder {string} has the user {string}") do |name, first_name|
  FactoryBot.create(:investor_access, entity: rlc_other_firm, investor: rlc_stakeholder(name, entity: rlc_other_firm), first_name:,
                                      granter: rlc_other_user)
end

Given("the core lists have these KYCs:") do |table|
  table.hashes.each do |row|
    FactoryBot.create(:investor_kyc, entity: @entity, investor: rlc_stakeholder(row["stakeholder"]), full_name: row["investing entity"],
                                     verified: row["verified"] == "yes", completed_by_investor: row["completed"] == "yes",
                                     expiry_date: Time.zone.today + 1.year)
  end
end

Given("the core lists have {int} more KYCs") do |count|
  count.times do |i|
    FactoryBot.create(:investor_kyc, entity: @entity, investor: rlc_stakeholder("Extra Stakeholder #{i + 1}"), full_name: "Extra Entity #{i + 1}",
                                     verified: false, completed_by_investor: false)
  end
end

Given("another firm has the core KYC {string}") do |full_name|
  FactoryBot.create(:investor_kyc, entity: rlc_other_firm, investor: rlc_stakeholder("Their Stakeholder", entity: rlc_other_firm), full_name:,
                                   verified: false, completed_by_investor: false)
end

# An employee sees the KYCs committed to the funds they were given
Given("I was given a fund the KYC {string} is committed to") do |full_name|
  kyc = InvestorKyc.find_by!(entity: @entity, full_name:)
  fund = FactoryBot.create(:fund, entity: @entity, name: "Kyc Fund")
  FactoryBot.create(:capital_commitment, fund:, entity: @entity, investor: kyc.investor, investor_kyc: kyc)
  AccessRight.create!(entity: @entity, owner: fund, user_id: @user.id, notify: false, permissions: [:read])
end

Given("the core lists have these colleagues:") do |table|
  table.hashes.each do |row|
    user = FactoryBot.create(:user, entity: @entity, first_name: row["first name"], last_name: row["last name"], tag_list: row["tags"].presence)
    user.add_role(:company_admin) if row["role"] == "company_admin"
  end
end

Given("another firm has the colleague {string}") do |first_name|
  FactoryBot.create(:user, entity: rlc_other_firm, first_name:)
end

# My own name on the page, whoever I am signed in as
Given("my name on the core lists is {string}") do |full_name|
  first_name, last_name = full_name.split(" ", 2)
  @user.update!(first_name:, last_name:)
end

Given("the core lists have these documents:") do |table|
  root = Folder.where(entity: @entity).order(:id).first
  table.hashes.each do |row|
    folder = row["folder"].blank? ? root : (Folder.find_by(entity: @entity, name: row["folder"]) || Folder.create!(entity: @entity, parent: root, name: row["folder"], folder_type: :regular))
    FactoryBot.create(:document, entity: @entity, name: row["name"], folder:, user: @user, tag_list: row["tags"].presence, as_of: rlc_date(row["date"]))
  end
end

Given("the core lists have {int} more documents") do |count|
  root = Folder.where(entity: @entity).order(:id).first
  count.times { |i| FactoryBot.create(:document, entity: @entity, name: "Extra Document #{i + 1}", folder: root, user: @user) }
end

Given("another firm has the core document {string}") do |name|
  FactoryBot.create(:document, entity: rlc_other_firm, name:, folder: Folder.where(entity: rlc_other_firm).order(:id).first, user: rlc_other_user)
end

Given("the core lists have these notes:") do |table|
  table.hashes.each do |row|
    Note.create!(entity: @entity, user: row["by"] == "me" ? @user : rlc_user(row["by"]), details: row["details"], tags: row["tags"],
                 owner: Investor.find_by!(entity: @entity, investor_name: row["for"]), on: rlc_date(row["on"]))
  end
end

Given("the core lists have {int} more notes") do |count|
  count.times { |i| Note.create!(entity: @entity, user: @user, details: "Extra note #{i + 1}", owner: Investor.where(entity: @entity).first, on: rlc_date("-100")) }
end

Given("another firm has the core note {string}") do |details|
  Note.create!(entity: rlc_other_firm, user: rlc_other_user, details:, owner: rlc_stakeholder("Their Stakeholder", entity: rlc_other_firm),
               on: Time.zone.today)
end

# "assigned to": me, a colleague's name, or nobody
Given("the core lists have these tasks:") do |table|
  table.hashes.each do |row|
    assigned_to = { "me" => @user, "" => nil }.fetch(row["assigned to"]) { |name| rlc_user(name) }
    Task.create!(entity: @entity, for_entity: @entity, user: @user, details: row["details"], category: row["category"], assigned_to:,
                 owner: Investor.find_by!(entity: @entity, investor_name: row["for"]), due_date: rlc_date(row["due"]),
                 completed: row["completed"] == "yes", send_notification_flag: false)
  end
end

Given("the core lists have {int} more tasks") do |count|
  count.times do |i|
    Task.create!(entity: @entity, for_entity: @entity, user: @user, details: "Extra task #{i + 1}", completed: false, send_notification_flag: false,
                 owner: Investor.where(entity: @entity).first)
  end
end

Given("another firm has the core task {string}") do |details|
  Task.create!(entity: rlc_other_firm, for_entity: rlc_other_firm, user: rlc_other_user, details:, completed: false, send_notification_flag: false,
               owner: rlc_stakeholder("Their Stakeholder", entity: rlc_other_firm))
end

# "of": my firm, another firm, or CapHive (no firm: every firm sees it)
Given("the core lists have these task templates:") do |table|
  TaskTemplate.destroy_all
  firms = { "my firm" => @entity, "another firm" => rlc_other_firm, "CapHive" => nil }
  table.hashes.each do |row|
    FactoryBot.create(:task_template, entity: firms.fetch(row["of"]), details: row["details"], for_class: row["for"], tag_list: row["tags"],
                                      due_in_days: row["days"], help_link: nil, action_link: nil)
  end
end

Given("the core lists have {int} more task templates") do |count|
  count.times { |i| FactoryBot.create(:task_template, entity: @entity, details: "Extra template #{i + 1}", for_class: "Offer", help_link: nil) }
end

Given("the core lists have these reminders:") do |table|
  owner = Investor.where(entity: @entity).first || rlc_stakeholder("Reminder Stakeholder")
  table.hashes.each do |row|
    Reminder.create!(entity: @entity, owner:, note: row["note"], email: row["email"], due_date: rlc_date(row["due"]), sent: row["sent"] == "yes")
  end
end

Given("another firm has the core reminder {string}") do |note|
  Reminder.create!(entity: rlc_other_firm, owner: rlc_stakeholder("Their Stakeholder", entity: rlc_other_firm), note:, email: "x@example.com",
                   due_date: Time.zone.today)
end

# "of": me, a colleague, another firm, or CapHive (no firm)
Given("the core lists have these reports:") do |table|
  table.hashes.each do |row|
    entity, user = { "me" => [@entity, @user], "CapHive" => [nil, rlc_other_user], "another firm" => [rlc_other_firm, rlc_other_user] }
                   .fetch(row["of"]) { |name| [@entity, rlc_user(name)] }
    Report.create!(name: row["name"], category: row["category"], description: row["description"], tag_list: row["tags"], entity:, user:,
                   url: "/funds?filter=true", curr_role: "employee")
  end
end

Given("the core lists have these quick links:") do |table|
  QuickLink.destroy_all
  firms = { "my firm" => @entity, "another firm" => rlc_other_firm, "CapHive" => nil }
  table.hashes.each do |row|
    link = FactoryBot.create(:quick_link, entity: firms.fetch(row["of"]), name: row["name"], description: row["description"])
    link.quick_link_steps.create!(name: row["step"], description: "Open it", link: "/funds") if row["step"].present?
  end
end

Given("the core lists have {int} more quick links") do |count|
  count.times { |i| FactoryBot.create(:quick_link, entity: @entity, name: "Extra Link #{i + 1}") }
end

# "to": me, a colleague, or another firm's user. "email" is the outcome: sent, bounced, skipped or none
Given("the core lists have these notifications:") do |table|
  # Making the user a company admin has sent a security alert of its own
  Noticed::Notification.delete_all
  table.hashes.each do |row|
    firm, recipient = { "me" => [@entity, @user], "another firm" => [rlc_other_firm, rlc_other_user] }.fetch(row["to"]) { |name| [@entity, rlc_user(name)] }
    event = Noticed::Event.create!(record: firm, params: { entity_id: firm.id })
    Noticed::Notification.create!(event:, recipient:, subject: row["subject"], read_at: (Time.zone.now if row["read"] == "yes"),
                                  email_sent: row["email"] == "sent", bounced_at: (Time.zone.now if row["email"] == "bounced"),
                                  skip_reason: ("Too large" if row["email"] == "skipped"))
  end
end

Given("the core lists have {int} more notifications") do |count|
  count.times do |i|
    event = Noticed::Event.create!(record: @entity, params: { entity_id: @entity.id })
    Noticed::Notification.create!(event:, recipient: @user, subject: "Extra notice #{i + 1}")
  end
end

# "to": "stakeholder: X", "category: X" or "user: X"; "for" is one of the firm's funds
Given("the core lists have these access rights:") do |table|
  table.hashes.each do |row|
    kind, name = row["to"].split(": ", 2)
    to = case kind
         when "stakeholder" then { access_to_investor_id: Investor.find_by!(entity: @entity, investor_name: name).id }
         when "category" then { access_to_category: name }
         when "user" then { user_id: rlc_user(name).id, permissions: %i[read update] }
         end
    AccessRight.create!(entity: @entity, owner: Fund.find_by!(entity: @entity, name: row["for"]), notify: false, granted_by: @user, **to)
  end
end

Given("another firm has given a category access to its fund {string}") do |name|
  fund = FactoryBot.create(:fund, entity: rlc_other_firm, name:)
  AccessRight.create!(entity: rlc_other_firm, owner: fund, notify: false, access_to_category: "Their Category")
end

# The search boxes that ask Elasticsearch find only what was sent there; the suite sends nothing by itself.
# Only this worker's own index is written (test<TEST_ENV_NUMBER>_...)
Given("the search box can find every {string}") do |model_name|
  index = "#{model_name}Index".constantize
  index.purge!
  index.import!
  Chewy.client.indices.refresh(index: index.index_name)
end

# --- The page ----------------------------------------------------------------------------------------------------

# For pages that show no table; "the page should come from the app being tested" waits for one
Then("the page with the heading {string} should come from the app being tested") do |heading|
  expect(page).to have_css("h1, .nav-link", text: heading, wait: 20)
  drawn_by_rust = page.has_css?("#rendered-by-rust", visible: :all, wait: 0)
  expect(drawn_by_rust ? "Rust" : "Rails").to eq(RustBackend.enabled? ? "Rust" : "Rails")
end

Then("I should be denied the page") do
  expect(page).to have_text("Access Denied", wait: 20)
end

# The menu a row's button opens
Then("the row {string} of the {string} list should offer {string} in its menu") do |name, table_id, labels|
  row = rlc_row(table_id, name)
  row.find("td:last-child [data-bs-toggle='dropdown']").click
  # The document menu fetches Edit and Delete when it opens: wait for the last item expected
  row.find(".dropdown-menu.show .dropdown-item", text: rl_list(labels).last)
  expect(rlc_menu_items(row.find(".dropdown-menu.show"))).to eq(rl_list(labels))
  row.find("td:last-child [data-bs-toggle='dropdown']").click
end

Then("the row {string} of the {string} list should have no buttons") do |name, table_id|
  expect(rlc_row(table_id, name).all("td:last-child a, td:last-child button", wait: 0)).to be_empty
end

Then("the row {string} of the {string} list should say {string}") do |name, table_id, texts|
  row = rlc_row(table_id, name)
  rl_list(texts).each { |text| expect(row).to have_text(text) }
end

# Buttons that are an icon only: their label for screen readers
Then("the row {string} of the {string} list should have the icon buttons {string}") do |name, table_id, labels|
  buttons = rlc_row(table_id, name).all("td:last-child a, td:last-child button")
  expect(buttons.pluck("aria-label")).to eq(rl_list(labels))
end

When("I press the icon button {string} in the row {string} of the {string} list") do |label, name, table_id|
  rlc_row(table_id, name).find("td:last-child [aria-label='#{label}']").click
end

When("I choose {string} in the task filter {string}") do |option, select_name|
  find(".task-filter-bar select[name='#{select_name}']").select(option)
end

When("I search the documents for {string}") do |text|
  find("#documents_search input[name='search']").fill_in(with: text)
end

When("I click the notification card {string}") do |label|
  find("h6.card-subtitle", exact_text: label).click
end

# Report cards: the names, in the order shown
Then("the report cards should be {string}") do |names|
  shown = -> { all(".single-note-item h6.note-title a:first-child", wait: 0).map { |link| link.text.squish }.sort }
  gcs_eventually { shown.call == rl_list(names).sort }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "cards were #{shown.call.inspect}"
end

Then("the report card {string} should offer {string} in its menu") do |name, labels|
  card = find(".single-note-item", text: name)
  card.find("[data-bs-toggle='dropdown']").click
  expect(rlc_menu_items(card.find(".dropdown-menu.show"))).to eq(rl_list(labels))
  card.find("[data-bs-toggle='dropdown']").click
end

# Quick links: numbered bars that open
Then("the quick links should be:") do |table|
  expected = table.raw.flatten
  shown = -> { all(".accordion-item .accordion-button", wait: 0).map { |bar| bar.text.tr("\u00a0", " ").squish } }
  gcs_eventually { shown.call == expected }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "quick links were #{shown.call.inspect}"
end

Then("there should be {int} quick links on the page") do |count|
  expect(page).to have_css(".accordion-item", count:)
end

When("I open the quick link {string}") do |name|
  find(".accordion-button", text: name).click
  expect(page).to have_css(".accordion-collapse.show", wait: 10)
end

Then("the open quick link should show the step {string} and the buttons {string}") do |step_name, labels|
  within(".accordion-collapse.show") do
    expect(page).to have_css(".card-title", text: step_name)
    buttons = all(".accordion-body > a.btn, .accordion-body > form button", wait: 0).map { |button| button.text.squish }
    expect(buttons).to eq(rl_list(labels))
  end
end

# The Favorites table has no id
Then("the favorites list should be:") do |table|
  shown = lambda do
    all("table.jqDataTable tbody tr", wait: 0).map do |row|
      cells = row.all("td", wait: 0).map { |cell| cell.text.squish }
      [cells[1], cells[2], row.all("td:last-child .btn", wait: 0).map { |button| button.text.squish }.join(", ")]
    end
  end
  gcs_eventually { shown.call == table.rows }
rescue Capybara::ExpectationNotMet
  raise Capybara::ExpectationNotMet, "favorites were #{shown.call.inspect}"
end

# The funds of "my firm has {int} more funds"
Given("the core lists give the category {string} every extra fund") do |category|
  Fund.where(entity: @entity).where("name LIKE 'Extra Fund%'").find_each do |fund|
    AccessRight.create!(entity: @entity, owner: fund, notify: false, access_to_category: category, granted_by: @user)
  end
end
