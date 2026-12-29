# frozen_string_literal: true

# Steps for jarvis_distribution_management.feature and jarvis_distribution_panel.feature. The outbox world builds Demo Capital and Meera, the
# distribution review world the distribution and its payments, the Jarvis world the session. Gemini is never called.
module JarvisDistributionWorld
  def jd_dist(title) = CapitalDistribution.find_by!(title:)

  def jd_proposals = DistributionActionProposal.where(user_id: @outbox_meera.id).order(:id)

  # What her authenticator answers for a proposal. Signed from the row, so an old proposal can be tried too
  def jd_assertion(proposal)
    allowed = User.find(@outbox_meera.id).webauthn_credentials.pluck(:external_id)
    passkey_client(@outbox_meera).get(challenge: WebAuthn.configuration.encoder.encode(proposal.challenge_bytes), allow_credentials: allowed, user_verified: true).to_json
  end

  def jd_confirm(proposal, signed_for: proposal)
    # Kept so a scenario can read which payments the email job was given; it still runs
    allow(CapitalDistributionPaymentNotificationJob).to receive(:perform_later).and_wrap_original do |original, *args|
      @jd_email_args = args
      original.call(*args)
    end
    # Jobs run inline in the test environment, so the payments are marked by the time this answers
    outbox_request(:post, confirm_distribution_action_proposal_path(proposal), { assertion: jd_assertion(signed_for) }, stream: true)
  end

  def jd_text = CGI.unescapeHTML(@outbox_body.to_s.gsub(/<[^>]+>/, " ")).squish
end

World(JarvisDistributionWorld)

When("CapHive switches Jarvis off for Demo Capital") do
  # Read fresh: the outbox world's copy of the firm is stale once Jarvis was switched on
  firm = Entity.find_by!(name: "Demo Capital")
  firm.permissions.unset(:enable_jarvis)
  firm.save!(validate: false)
end

Given("Meera is an approver") { User.find(@outbox_meera.id).add_role(:approver) }

When("Meera is no longer an approver") { User.find(@outbox_meera.id).remove_role(:approver) }

Given("{string} is already approved") { |title| jd_dist(title).update_columns(approved: true) }

Given("Meera prepared {string}") { |title| jd_dist(title).record_preparer!(User.find(@outbox_meera.id), role: :edited) }

Given("the payment of {string} in {string} becomes {int}") do |investor, title, amount|
  jd_dist(title).capital_distribution_payments.find_by!(investor_name: investor).update_columns(net_payable_cents: amount * 100)
end

Given("{string} also pays {string} {int}, already completed") do |title, investor, amount|
  dist = jd_dist(title)
  jrd_payment(dist.fund, dist, { "investor" => investor, "gross" => amount, "net" => amount, "percentage" => 10, "completed" => "yes", "notice sent" => "no" })
end

Given("the payment of {string} in {string} is already completed") do |investor, title|
  jd_dist(title).capital_distribution_payments.find_by!(investor_name: investor).update_columns(completed: true)
end

Then("the emails were started for only {string}") do |investor|
  payment = CapitalDistributionPayment.find_by!(investor_name: investor)
  expect(@jd_email_args).to eq([payment.capital_distribution_id, @outbox_meera.id, [payment.id]])
end

When(/^Jarvis calls "([^"]*)" with (\{.*\})$/) { |name, json| jo_tool(name, JSON.parse(json)) }

When(/^Jarvis calls "([^"]*)" on "([^"]*)" with (\{.*\})$/) do |name, title, json|
  jo_tool(name, JSON.parse(json).merge("capital_distribution_id" => jd_dist(title).id))
end

When(/^Jarvis calls "([^"]*)" on "([^"]*)" with (\{.*\}) as call "([^"]*)"$/) do |name, title, json, ref|
  jo_tool(name, JSON.parse(json).merge("capital_distribution_id" => jd_dist(title).id), ref:)
end

When("Jarvis proposes the new distribution {string} of {string} with an income of {int}") do |title, fund_name, income|
  fund = Fund.find_by!(name: fund_name, entity_id: @outbox_meera.entity_id)
  # The shares come from the commitments' own percentages, which the factory leaves at 0
  fund.capital_commitments.each { |commitment| commitment.update_columns(percentage: 100.0 / fund.capital_commitments.count) }
  jo_tool("propose_new_distribution", { "fund_id" => fund.id, "title" => title, "distribution_date" => Time.zone.today.iso8601, "income" => income })
end

When("Meera opens the proposal") { outbox_request(:get, distribution_action_proposal_path(jd_proposals.last), {}, stream: true) }

When("Meera confirms the proposal with her passkey") { jd_confirm(jd_proposals.last) }

When("Meera confirms the first proposal with her passkey") { jd_confirm(jd_proposals.first) }

When("Meera confirms the proposal with the answer she signed for the first one") { jd_confirm(jd_proposals.last, signed_for: jd_proposals.first) }

When("a colleague opens Meera's proposal") do
  colleague = outbox_user("Arjun Rao")
  @jd_colleague = ActionDispatch::Integration::Session.new(Rails.application)
  integration_sign_in(@jd_colleague, colleague)
  @jd_colleague.get distribution_action_proposal_path(jd_proposals.last)
end

Then("the colleague gets {string}") do |text|
  expect(@jd_colleague.response.status).to eq(404)
  expect(@jd_colleague.response.body).to include(text)
end

Then("the distribution popup says {string}") { |text| expect(jd_text).to include(text) }

Then("{string} is not approved") { |title| expect(jd_dist(title).approved).to be(false) }

Then("{string} is approved by Meera") do |title|
  eventually { expect(jd_dist(title).attributes.values_at("approved", "approved_by_user_id")).to eq([true, @outbox_meera.id]) }
end

Then("the completed payments of {string} are {string}") do |title, names|
  expect(jd_dist(title).capital_distribution_payments.where(completed: true).pluck(:investor_name)).to match_array(names.split(", "))
end

Then("{string} does not exist") { |title| expect(CapitalDistribution.exists?(title:)).to be(false) }

Then("{string} exists with an income of {int} and is not approved") do |title, income|
  dist = jd_dist(title)
  expect([dist.income_cents.to_i, dist.approved]).to eq([income * 100, false])
end

Then("no distribution proposal exists") { expect(jd_proposals.count).to eq(0) }

Then("{int} distribution proposal exists") { |count| expect(jd_proposals.count).to eq(count) }

# ── The panel in a real browser ──

Given("the fake Gemini will propose approving {string}") do |title|
  script = [{ heard: "approve #{title}" },
            { toolCall: { id: "pd_1", name: "propose_distribution_action", args: { capital_distribution_id: jd_dist(title).id, action: "approve" } } },
            { turnComplete: true }, { spoken: "Confirm on the card to approve it." }, { audio: true }, { turnComplete: true }].to_json
  page.execute_script("window.__jarvisFakeScript = #{script}")
end

When("Meera opens the distribution card on the panel") do
  find("#{JARVIS_PANEL} a[id^='jarvis_distribution_review_']", wait: 10).click
  expect(page).to have_css("#distribution_action_modal.show", wait: 10)
end

When("Meera confirms the distribution popup with her passkey") do
  page.execute_script(<<~JS)
    window.__jarvisFakeScript = [{"spoken": "It is approved."}, {"audio": true}, {"turnComplete": true}]
    const el = document.getElementById("distribution_action_modal")
    window.Stimulus.getControllerForElementAndIdentifier(el, "distribution-action").post({ assertion: #{jd_assertion(jd_proposals.last).to_json} })
  JS
end

When("Meera presses the passkey button in the distribution popup") { find_by_id("distribution_action_passkey").click }

Then("the open distribution popup shows {string}") { |text| expect(find_by_id("distribution_action_modal")).to have_content(text, wait: 10) }

Then("the panel's distribution card shows {string}") { |text| expect(page).to have_css("#{JARVIS_PANEL} [data-jarvis-distribution='done']", text:, wait: 10) }
