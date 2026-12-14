# frozen_string_literal: true

# Steps for cancelling a payout batch and marking its payments completed (distribution-payout-files, phase 4):
#   features/funds/payout_files/payout_batches.feature   F5 — Cancel Batch, Mark Completed, the completion job
#   features/security/payout_files_access.feature        F6 — X36 (access lost before the job ran)
#
# Built on PayoutFilesWorld and PayoutBatchesWorld. "When" steps drive the batch view and its two popups in the
# browser; PayoutBatchCompleteJob runs inline, and the messages it sends the user are kept (they are toasts, not
# stored). The "directly" steps are crafted requests in the user's own session.
module PayoutBatchCloseWorld
  # Keeps every message PayoutBatchCompleteJob sends, and counts payment updates (E87); set up once per scenario
  def pc_watch_job
    return if @pc_messages

    @pc_messages = []
    @pc_updates = 0
    messages = @pc_messages
    allow_any_instance_of(PayoutBatchCompleteJob).to receive(:send_notification).and_wrap_original do |original, message, *rest|
      messages << message
      original.call(message, *rest)
    end
    # E86 — journey re-checks are recorded by the distribution journey's own spy (capital_distribution_journey_steps.rb)
    DistributionJourneyActivitySpy.rechecked = []
    world = self
    allow(CapitalDistributionPaymentUpdate).to receive(:call).and_wrap_original do |original, **kwargs|
      world.instance_variable_set(:@pc_updates, world.instance_variable_get(:@pc_updates) + 1)
      first = world.instance_variable_get(:@pc_updates) == 1
      # E95 — another run completes a payment this run has already loaded, just before this run's first update;
      # E100 — the first update raises
      world.instance_variable_get(:@pc_before_first)&.call if first
      result = original.call(**kwargs)
      # E94 — a cancel lands just after this run's first update; E101 — that update recomputed the net payable
      world.instance_variable_get(:@pc_after_first)&.call(kwargs[:capital_distribution_payment]) if first
      result
    end
  end

  def pc_open_batch(number, title)
    pb_open_distribution(title)
    find("#payout_files_tab_link").click
    expect(page).to have_css("#payout_batches_card")
    find("#view_payout_batch_#{number}").click
    expect(page).to have_css("#payout_batch_card")
  end

  def pc_open_popup(button, modal)
    find("##{button}").click
    expect(page).to have_css("##{modal}.show")
  end

  def pc_cancel(reason)
    pc_open_popup("cancel_payout_batch", "payoutCancelModal")
    find("#payout_batch_cancel_reason").fill_in(with: reason)
    find("#cancel_payout_batch_submit").click
  end
end
World(PayoutBatchCloseWorld)

# ── setup ─────────────────────────────────────────────────────────────────────

Given("payment {string} has the payment date {string}") do |key, date|
  pb_payment(key).update_columns(payment_date: Date.iso8601(date))
end

# E84 — someone ticks it by hand while the popup is open
Given("payment {string} is completed by hand on {string} meanwhile") do |key, date|
  pb_payment(key).update_columns(completed: true, payment_date: Date.iso8601(date))
end

# E94 — Anil cancels the batch (in his own session) while Meera's completion job is between payments
Given("{string} cancels batch {int} of {string} while the completion job runs") do |first, number, title|
  pc_watch_job
  batch = pb_batch(number, title)
  user = pf_user(first)
  @pc_after_first = ->(_payment) { batch.reload.cancel!(by: user, reason: "Bank rejected the whole file") }
end

# E95 — a second run (double click, colleague, retry) gets to a payment first
Given("another run completes payment {string} on {string} while the completion job runs") do |key, date|
  pc_watch_job
  payment = pb_payment(key)
  @pc_before_first = -> { payment.update_columns(completed: true, payment_date: Date.iso8601(date)) }
end

# E100 — the first payment's update raises (a callback, a fee lookup, a lost record)
Given("completing the first payment raises an error") do
  pc_watch_job
  @pc_before_first = -> { raise ActiveRecord::RecordNotFound, "Couldn't find CapitalCommitment" }
end

# E101 — the first payment's net payable is recomputed lower than the file paid (a fee entry added since)
Given("completing the first payment recomputes its net payable {int} dollars lower") do |dollars|
  pc_watch_job
  @pc_after_first = lambda do |payment|
    payment.net_payable_cents -= dollars * 100
    payment.save!(validate: false)
  end
end

# E99 — every payment ticked Completed by hand after the page loaded
Given("every payment of {string} is completed by hand meanwhile") do |title|
  pb_distribution(title).capital_distribution_payments.find_each { |payment| payment.update_columns(completed: true) }
end

Given("{string} loses access to the fund {string}") do |first, fund_name|
  AccessRight.where(user_id: pf_user(first).id, owner: pf_fund(fund_name)).find_each(&:destroy)
end

# ── on the page ───────────────────────────────────────────────────────────────

When("{string} opens batch {int} of {string}") do |_first, number, title|
  pc_open_batch(number, title)
end

When("{string} cancels the batch with the reason {string}") do |_first, reason|
  pc_cancel(reason)
  expect(page).to have_css("#payout_batch_notice", text: "cancelled")
  expect(page).to have_no_css(".modal.show")
end

When("{string} tries to cancel the batch with the reason {string}") do |_first, reason|
  pc_cancel(reason)
  expect(page).to have_css("#payout_cancel_errors")
end

When("{string} opens the Cancel Batch popup") do |_first|
  pc_open_popup("cancel_payout_batch", "payoutCancelModal")
end

When("{string} closes the popup") do |_first|
  find(".modal.show .btn-close").click
  expect(page).to have_no_css(".modal.show")
end

When("{string} opens Mark Completed") do |_first|
  pc_watch_job
  pc_open_popup("mark_payout_batch_completed", "payoutCompleteModal")
end

When("{string} unticks {string} in the popup") do |_first, name|
  within("#payout_complete_payments") { find("label", text: name).click }
end

When("{string} confirms Mark Completed") do |_first|
  find("#mark_payout_batch_completed_submit").click
  expect(page).to have_css("#payout_batch_notice", text: "Marking")
  expect(page).to have_no_css(".modal.show")
end

# ── crafted requests ─────────────────────────────────────────────────────────

When("{string} sends {word} for batch {int} of {string} directly") do |first, action, number, title|
  @pf_direct = pb_session(first)
  batch = pb_batch(number, title)
  case action
  when "cancel" then @pf_direct.patch(cancel_payout_batch_path(batch), params: { payout_batch: { cancel_reason: "Crafted second cancel" } })
  when "complete" then @pf_direct.patch(complete_payout_batch_path(batch), params: { complete_open: "1" })
  # E93 — a crafted hash in place of the list of unticked ids
  when "complete-hash" then @pf_direct.patch(complete_payout_batch_path(batch), params: { complete_open: "1", excluded_ids: { "a" => "1" } })
  else raise "unknown batch action #{action}"
  end
end

# X36, E87 — the job itself, as Sidekiq would run it (again)
When("the completion job runs for batch {int} of {string} with {string} for {string}") do |number, title, keys, first|
  pc_watch_job
  # E87 counts this run's updates only
  @pc_updates = 0
  # E96 — a deleted payment is still in the batch, under the investor name as written
  batch = pb_batch(number, title)
  ids = keys.split(/,\s*/).map do |key|
    batch.payout_batch_items.find_by!(investor_name: PayoutBatchesWorld::PAYMENTS.fetch(key)[:name]).capital_distribution_payment_id
  end
  PayoutBatchCompleteJob.perform_now(batch.id, ids, pf_user(first).id)
end

# ── what it did ──────────────────────────────────────────────────────────────

Then("the Mark Completed popup says {string}") do |text|
  expect(page).to have_css("#payoutCompleteModal", text: pb_text(text))
end

Then("the Mark Completed button says {string}") do |text|
  expect(page).to have_css("#mark_payout_batch_completed_submit", text:)
end

# E98 — the form carries only the unticked payments, never one field per ticked payment
Then("the Mark Completed form sends only {string} as left out") do |name|
  left_out = PayoutBatchesWorld::PAYMENTS.values.select { |payment| payment[:name] == name }.pluck(:folio)
  ids = pb_distribution("Q3 2026 Income").capital_distribution_payments.where(folio_id: left_out).pluck(:id).map(&:to_s)
  within("#payout_complete_form") do
    expect(all("input[name='excluded_ids[]']", visible: :all).map(&:value)).to eq(ids)
    expect(page).to have_no_css("input[name='payment_ids[]']", visible: :all)
  end
end

Then("the Mark Completed button can't be clicked") do
  expect(page).to have_button("mark_payout_batch_completed_submit", disabled: true)
end

Then("the Cancel Batch popup says {string}") do |text|
  expect(page).to have_css("#payoutCancelModal", text:)
end

# X27 — said once, and what was typed is still there to fix
Then("the cancel error says {string}") do |text|
  expect(find("#payout_cancel_errors").text).to eq(text)
  expect(find("#payout_batch_cancel_reason").value).not_to be_empty
end

Then("the batch status says {string}") do |text|
  expect(page).to have_css("#payout_batch_card .card-header .badge", text:)
end

PC_BUTTONS = { "Cancel Batch" => "cancel_payout_batch", "Mark Completed" => "mark_payout_batch_completed" }.freeze

Then("the batch has no {string} button") do |label|
  expect(page).to have_css("#payout_batch_card")
  expect(page).to have_no_css("##{PC_BUTTONS.fetch(label)}")
end

Then("the batch has a {string} button") do |label|
  expect(page).to have_css("##{PC_BUTTONS.fetch(label)}")
end

Then("the payout request is refused with status {int} and {string}") do |status, text|
  expect([@pf_direct.response.status, CGI.unescapeHTML(@pf_direct.response.body).include?(text)]).to eq([status, true])
end

Then("payment {string} is completed on {string}") do |key, date|
  payment = pb_payment(key)
  expect([payment.completed, payment.payment_date]).to eq([true, Date.iso8601(date)])
end

Then("payment {string} is not completed") do |key|
  expect(pb_payment(key).completed).to be(false)
end

Then("{string} got the payout message {string}") do |_first, message|
  expect(@pc_messages).to include(message)
end

Then("batch {int} of {string} has the cancel reason {string}") do |number, title, reason|
  expect(pb_batch(number, title).cancel_reason).to eq(reason)
end

Then("batch {int} of {string} is not cancelled") do |number, title|
  batch = pb_batch(number, title)
  expect([batch.status, batch.cancel_reason]).to eq(["open", nil])
end

Then("the journey of {string} was re-checked") do |title|
  expect(DistributionJourneyActivitySpy.rechecked).to include(pb_distribution(title).id)
end

Then("no payment was updated by that run") do
  expect(@pc_updates).to eq(0)
end

Then("{string} received no email and no bell") do |first|
  email = @pb_contacts.fetch(first)
  expect(ActionMailer::Base.deliveries.select { |mail| Array(mail.to).include?(email) }).to be_empty
  expect(Noticed::Notification.where(recipient: User.find_by(email:))).to be_empty
end
