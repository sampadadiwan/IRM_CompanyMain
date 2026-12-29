# frozen_string_literal: true

# Steps for add-jarvis-wow phase 2 (briefing card, Brief me, switches): the card the panel fetches, Dismiss, the spoken `read_briefing`
# call through the real tool-call endpoint, and the house rules switches. Gemini is never called: sessions are written straight to the
# database. Helpers are prefixed `jbc_`. Business rules: openspec/changes/add-jarvis-wow/business-rules.md § 2.

module JarvisBriefingCardSteps
  LATE = ["Bhavna Shah", "Chetan Rao", "Deepa Menon", "Esha Kapoor"].freeze

  # One sitting of the user, written directly (the marker carrier, or an open sitting for Brief me)
  def jbc_session(user, status: "open", created_at: nil, briefed_through: nil)
    JarvisSession.create!(entity_id: user.entity_id, user_id: user.id, status:, expires_at: 15.minutes.from_now, live_model: "gemini-live-1",
                          lookup_limit: 150, minute_limit: 30, briefed_through:, created_at: created_at || Time.current)
  end

  def jbc_open_session(user) = JarvisSession.where(user_id: user.id, status: "open").order(:id).last || jbc_session(user)

  # The firm's briefing day (H401, H402 at Demo Capital): Call 4 overdue with ₹3,00,00,000 owed by 6, Anil's ₹1,10,00,000 payment at 08:12,
  # Gita's ₹10,00,000 (under the line), swept at 08:15. Meera can open Fund II only, never Fund IX.
  def jbc_briefing_day
    jbe_rule("Demo Capital").update!(briefing_kinds: %w[call_overdue payment_large], briefing_large_amount: 10_000_000)
    @fund2 = jarvis_fund("Fund II")
    @fund9 = jarvis_fund("Fund IX")
    jbe_call(@fund2, "Call 4", "17/12/2026", 30_000_000)
    call = CapitalCall.find(jbe_subjects.fetch("Call 4").last)
    LATE.each { |name| jarvis_remittance(@fund2, call, name, 5_000_000) }
    jbe_payment(call, "Anil Kulkarni", 11_000_000, "18/12/2026", "18/12/2026 08:12")
    jbe_payment(call, "Gita Nair", 1_000_000, "18/12/2026", "18/12/2026 08:12")
    meera = jarvis_user_named("Meera")
    meera.remove_role(:company_admin)
    AccessRight.create!(entity: jarvis_firm("Demo Capital"), owner: @fund2, user_id: meera.id, notify: false, permissions: [:read])
    travel_to(jarvis_time("18/12/2026 08:15"))
    JarvisBriefingSweep.call(jarvis_firm("Demo Capital"))
  end

  # The panel's own fetch of the card, as the user
  def jbc_open_panel(user, at: nil)
    travel_to(jarvis_time(at)) if at
    jarvis_sign_in_as(user)
    page.driver.header("Accept", "text/html")
    page.driver.submit(:get, "/jarvis_briefing", {})
    @jbc_status = page.driver.response.status
    @jbc_body = page.driver.response.body.to_s
    @jbc_text = Nokogiri::HTML(@jbc_body).text.squish
  end

  # Statements the code chose to make while the inbox builds the card (schema reflection and transaction bookkeeping left out)
  def jbc_queries
    count = 0
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
      next if %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:cached] || payload[:sql].to_s.match?(/\A\s*(BEGIN|COMMIT|SAVEPOINT|RELEASE)/i)

      count += 1
    end
    yield
    count
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end

  def jbc_marker(user) = JarvisSession.where(user_id: user.id).maximum(:briefed_through)
end

World(JarvisBriefingCardSteps)

Given("the briefing day of Demo Capital has been noted") { jbc_briefing_day }

Given("Meera last heard a briefing at {string}") do |time|
  @jbc_marker = jbc_session(jarvis_user_named("Meera"), status: "ended", briefed_through: jarvis_time(time))
end

Given("Meera has never used Jarvis") { JarvisSession.where(user_id: jarvis_user_named("Meera").id).delete_all }

Given("Demo Capital has {int} more overdue calls on {string} noted by the sweep") do |count, fund|
  fund = jarvis_fund(fund)
  rows = Array.new(count) do |i|
    jbe_call(fund, "Late call #{i + 1}", "17/12/2026", 1_000_000 + i)
    ["CapitalCall", jbe_subjects.fetch("Late call #{i + 1}").last, "call_overdue:#{jbe_subjects.fetch("Late call #{i + 1}").last}"]
  end
  rows.each do |type, id, key|
    JarvisBriefingEvent.create!(entity: jarvis_firm("Demo Capital"), kind: "call_overdue", subject_type: type, subject_id: id, fund_id: fund.id,
                                occurred_at: jarvis_time("18/12/2026 00:00"), dedupe_key: key)
  end
end

Given("Fund IX of Demo Capital has {string} overdue and noted by the sweep") do |name|
  call = jbe_call(@fund9, name, "17/12/2026", 20_000_000)
  JarvisBriefingEvent.create!(entity: jarvis_firm("Demo Capital"), kind: "call_overdue", subject_type: "CapitalCall", subject_id: call.id, fund_id: @fund9.id,
                              occurred_at: jarvis_time("18/12/2026 00:00"), dedupe_key: "call_overdue:#{call.id}")
end

Given("Northwind has {string} overdue and noted by the sweep") do |name|
  firm = jarvis_firm("Northwind")
  jbe_rule("Northwind").update!(briefing_kinds: %w[call_overdue])
  call = jbe_call(jarvis_fund("Fund N", "Northwind"), name, "17/12/2026", 5_000_000)
  JarvisBriefingEvent.create!(entity: firm, kind: "call_overdue", subject_type: "CapitalCall", subject_id: call.id, fund_id: call.fund_id,
                              occurred_at: jarvis_time("18/12/2026 00:00"), dedupe_key: "call_overdue:#{call.id}")
end

Given("{string} has {string} on {string} overdue and noted by the sweep with the kinds {string}") do |firm, name, fund, kinds|
  jbe_rule(firm).update!(briefing_kinds: kinds.split(",").map(&:strip))
  jbe_call(jarvis_fund(fund, firm), name, "17/12/2026", 9_000_000)
  JarvisBriefingSweep.call(jarvis_firm(firm))
end

Given("the call {string} is deleted") { |name| CapitalCall.find(jbe_subjects.fetch(name).last).destroy }

# ── Actions ──

When("{word} opens the Jarvis panel at {string}") { |first, time| jbc_open_panel(jarvis_user_named(first), at: time) }
When("{word} opens the Jarvis panel") { |first| jbc_open_panel(jarvis_user_named(first)) }

When("Meera opens the Jarvis panel counting queries") do
  meera = jarvis_user_named("Meera")
  @jbc_queries = jbc_queries { JarvisBriefingInbox.for(meera) }
end

When("Meera presses Dismiss on the card") do
  through = Nokogiri::HTML(@jbc_body).at_css("[data-through]")["data-through"]
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  jarvis_json_post("/jarvis_briefing/dismiss", { through: })
end

When("Meera posts a dismiss reaching {string}") do |time|
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  jarvis_json_post("/jarvis_briefing/dismiss", { through: jarvis_time(time).iso8601 })
end

When("Meera starts a Jarvis sitting at {string}") do |time|
  travel_to(jarvis_time(time))
  jarvis_sign_in_as(jarvis_user_named("Meera"))
  @jbc_session = jbc_session(jarvis_user_named("Meera"))
end

When("Jarvis calls read_briefing as {string}") do |ref|
  jarvis_sign_in_as(@jbc_session.user) unless @jbc_session.nil?
  jarvis_tool_call(@jbc_session, ref, "read_briefing", {})
end

When("{word} posts a dismiss for {word}'s open session") do |poster, owner|
  victim = jbc_open_session(jarvis_user_named(owner))
  @jbc_victim_marker = victim.reload.briefed_through
  jarvis_sign_in_as(jarvis_user_named(poster))
  jarvis_json_post("/jarvis_briefing/dismiss", { session_id: victim.id, through: jarvis_time("18/12/2026 08:12").iso8601 })
  @jbc_victim = victim
end

When("Arjun saves the briefing switches {string} with a large payment of {string}") do |kinds, amount|
  jarvis_open_house_rules_as("Arjun")
  { "call_overdue" => "Overdue capital calls", "kyc_expired" => "Expired KYCs", "payment_large" => "Large payments", "documents_added" => "Documents added" }.each do |kind, label|
    kinds.split(",").map(&:strip).include?(kind) ? check(label) : uncheck(label)
  end
  fill_in("Large payment from", with: amount)
  click_button("Save")
end

# ── Outcomes ──

Then("the briefing card says {string}") { |text| expect(@jbc_text).to include(text) }
Then("the briefing card lists {string}") { |text| expect(@jbc_text).to include(text) }
Then("the briefing card does not list {string}") { |text| expect(@jbc_text).not_to include(text) }
Then("there is no briefing card") { expect(@jbc_status).to eq(204) }
Then("the briefing card has {int} lines") { |count| expect(Nokogiri::HTML(@jbc_body).css("li").size).to eq(count) }
Then("the briefing card has the buttons Dismiss and Brief me") do
  expect(@jbc_text).to include("Dismiss").and include("Brief me")
end
Then("the briefing card's lines are links to the records") do
  hrefs = Nokogiri::HTML(@jbc_body).css("li a").pluck("href")
  hrefs.each { |href| expect(href).to match(%r{\A/(capital_calls|capital_remittances|investor_kycs|individual_kycs|funds)/\d+\z}) }
end

Then("Meera still has {int} Jarvis session(s)") { |count| expect(JarvisSession.where(user_id: jarvis_user_named("Meera").id).count).to eq(count) }

Then("Meera has no Jarvis sitting open") { expect(JarvisSession.where(user_id: jarvis_user_named("Meera").id, status: "open").count).to eq(0) }

Then("the answer for the model lists {int} lines and says {string}") do |count, more|
  expect(jarvis_for_model["data"].size).to eq(count)
  expect(jarvis_for_model["more"]).to eq(more)
end

Then("the answer for the model says {string} for {string}") do |spoken, who|
  row = jarvis_for_model["data"].detect { |line| line["item"].include?(who) }
  expect(row.values.compact.map(&:to_s)).to include(spoken)
end

Then("the briefing answer is {string}") { |text| expect(jarvis_for_model).to eq(text) }

Then("Meera's briefing marker is {string}") { |time| expect(jbc_marker(jarvis_user_named("Meera"))).to eq(jarvis_time(time)) }

Then("{word}'s session marker is unchanged") do |_first|
  expect(@jbc_victim.reload.briefed_through).to eq(@jbc_victim_marker)
end

Then("the request is refused as not found") { expect(@jarvis_status).to eq(404) }
Then("the request is refused as not valid") { expect(@jarvis_status).to eq(422) }

Then("the inbox took at most {int} queries") { |limit| expect(@jbc_queries).to be <= limit }

Then("the briefing switches of Demo Capital are {string} and the line is {int}") do |kinds, amount|
  rule = jarvis_rule
  expect(rule.briefing_kinds).to match_array(kinds.split(",").map(&:strip))
  expect(rule.briefing_large_amount).to eq(amount)
end

Given("{word} last heard nothing") { |first| JarvisSession.where(user_id: jarvis_user_named(first).id).update_all(briefed_through: nil) }

Then("the answer for the model lists {int} lines and says nothing more") do |count|
  expect(jarvis_for_model["data"].size).to eq(count)
  expect(jarvis_for_model).not_to have_key("more")
end

# For E431: the line of one call, as the card shows it
Then("the briefing line for {string} says it is outstanding and names no debtors") do |name|
  line = Nokogiri::HTML(@jbc_body).css("li").map { |li| li.text.squish }.find { |text| text.include?(name) }
  expect(line).to include("outstanding")
  expect(line).not_to include("owed by")
end
