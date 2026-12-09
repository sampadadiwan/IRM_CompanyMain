# frozen_string_literal: true

# ⑧ Mark Completed: completes the ticked payments of a payout batch once the bank has paid them, exactly as ticking
# Completed on each payment does (CapitalDistributionPaymentUpdate — roll-ups, audits; investors are emailed when the
# distribution's notices are sent, as today), with the batch's effective date as the payment date. Then moves the
# distribution's journey on and tells the user how it went.
# openspec/changes/distribution-payout-files/design.md (D11, card ⑧ "Mark completed")
# Worked examples H25, H26, E83–E87, E94–E96, E100, E101, X36 — openspec/changes/distribution-payout-files/business-rules.md § 8
class PayoutBatchCompleteJob < ApplicationJob
  queue_as :default

  def perform(batch_id, payment_ids, user_id)
    # The user or the batch was deleted before the job ran: nothing to complete, nobody to tell. Only these two
    # lookups end the job quietly — a RecordNotFound inside a payment's update is that payment's error (E100).
    user = User.find_by(id: user_id)
    batch = PayoutBatch.includes(:capital_distribution).find_by(id: batch_id)
    return unless user && batch

    Chewy.strategy(:sidekiq) do
      # X36, Security item 6 — the user's rights are checked again when the job runs, not only at the click
      refusal = refusal_for(user, batch)
      next send_notification("Couldn't mark payments completed: #{refusal}", user.id, "danger") if refusal

      complete(batch, payment_ids, user)
    end
  end

  private

  def refusal_for(user, batch)
    may_complete = PayoutBatchPolicy.new(user, batch).show? && CapitalDistributionPolicy.new(user, batch.capital_distribution).payments_completed?
    return "you no longer have access to #{batch.capital_distribution.title}" unless may_complete
    return "#{batch} was cancelled" if batch.cancelled?

    nil
  end

  def complete(batch, payment_ids, user)
    # Only payments this batch holds: an id from elsewhere is ignored. Names and amounts are as written in the file.
    items = batch.payout_batch_items.where(capital_distribution_payment_id: Array(payment_ids).map(&:to_i))
                 .pluck(:capital_distribution_payment_id, :investor_name, :amount_cents)
                 .to_h { |id, name, cents| [id, { name:, cents: }] }
    # One snapshot of where each payment stands, so every id lands in exactly one count (review: a payment completed
    # after a separate count but before its rows loaded was counted nowhere)
    open_ids, completed_ids = CapitalDistributionPayment.where(id: items.keys, capital_distribution_id: batch.capital_distribution_id)
                                                        .pluck(:id, :completed).partition { |_id, completed| !completed }.map { |pairs| pairs.map(&:first) }
    tally = { done: 0, already: completed_ids.size, failed: [], changed: [], stopped: false }
    # E96 — deleted since the click: named, never silently dropped
    tally[:failed] += (items.keys - open_ids - completed_ids).map { |id| "#{items[id][:name]} (deleted)" }

    # The save callbacks read these per payment (as CapitalDistributionsController#payments_completed, plus the
    # distribution, commitment and firm settings Prosopite found re-read per row)
    CapitalDistributionPayment.where(id: open_ids)
                              .includes(:investor, :fund, :form_type, :documents, :capital_distribution, :capital_commitment, entity: :entity_setting)
                              .find_each do |payment|
      outcome = complete_one(batch, payment)
      # E94 — cancelled while the job ran: stop; the rest are free for a new file
      if outcome == :cancelled
        tally[:stopped] = true
        break
      end

      count(tally, outcome, payment, items[payment.id])
    end
    # E86 — the journey moves past its pay step once every payment is completed (no-op without a journey)
    batch.capital_distribution.journey_progress!(actor: user)
    level = tally[:done] + tally[:already] == items.size && tally[:changed].empty? ? "success" : "warning"
    send_notification(done_message(batch, tally, items.size), user.id, level)
  end

  # One payment, under the batch's row lock — the lock PayoutBatch#cancel! takes — so a cancel lands either before
  # this payment (E94, it stays unpaid) or after it, never between the check and the update.
  def complete_one(batch, payment)
    batch.with_lock do
      next :cancelled if batch.cancelled?
      # E95 — claimed with a row lock: a second run (a double click, a colleague, a retry), or a hand tick since the
      # snapshot, finds it completed here and skips it, so the roll-ups never count it twice
      next :already unless CapitalDistributionPayment.where(id: payment.id, completed: false).lock.exists?

      payment.completed = true
      # E85 — the date the bank paid on, even over a date typed earlier
      payment.payment_date = batch.effective_date
      CapitalDistributionPaymentUpdate.call(capital_distribution_payment: payment).success? ? :done : :failed
    end
  rescue StandardError => e
    # E100 — one payment's error (a callback, a fee lookup, a lost record) is that payment's failure: the rest still
    # run, the user is still told, and the developers get the exception
    ExceptionNotifier.notify_exception(e, data: { capital_distribution_payment_id: payment.id, what: "PayoutBatchCompleteJob#complete_one" })
    payment.errors.add(:base, "couldn't be saved")
    :failed
  end

  def count(tally, outcome, payment, item)
    case outcome
    when :done
      tally[:done] += 1
      # E101 — completing recomputes the net payable, as ticking Completed does; when it no longer matches what the
      # file paid (both in whole cents, as the file writes them — E27, E43), the message names the payment so the ledger
      # and the bank can be reconciled
      written = item[:cents].to_d.truncate
      now = payment.net_payable_cents.to_d.truncate
      tally[:changed] << "#{item[:name]} (#{money(written, payment)} in the file, now #{money(now, payment)})" if now != written
    when :already then tally[:already] += 1
    # E96 — named with the reason, so the user can fix it
    else tally[:failed] << "#{item[:name]} (#{payment.errors.full_messages.to_sentence.presence || 'not saved'})"
    end
  end

  def money(cents, payment)
    Money.new(cents, payment.net_payable.currency).format
  end

  # H25 "2 of 2 payments marked completed for Batch #1"; E84 "… (1 was already completed)";
  # E94 "… Stopped: Batch #1 was cancelled meanwhile"; E96 "… Not completed: R. Iyer (deleted)";
  # E101 "… Net payable changed since the file: R. Iyer ($250,000.00 in the file, now $249,850.00)"
  def done_message(batch, tally, total)
    already = tally[:already]
    message = "#{tally[:done]} of #{total} payments marked completed for #{batch}"
    message += " (#{already} #{already == 1 ? 'was' : 'were'} already completed)" if already.positive?
    message += ". Stopped: #{batch} was cancelled meanwhile" if tally[:stopped]
    message += ". Not completed: #{tally[:failed].join(', ')}" if tally[:failed].any?
    message += ". Net payable changed since the file: #{tally[:changed].join(', ')}" if tally[:changed].any?
    message
  end
end
