# frozen_string_literal: true

# ⑦ Approver alerts for payout files, sent at most once each.
#   "format" — a saved change to a fund's payout file format needs a second approver (H8)
#   "batch"  — a payout file was downloaded (H24)
# Claimed with a conditional UPDATE on approvers_notified_at before anything is sent, so a Sidekiq retry or a second
# run sends nothing twice (E22). A format's stamp is cleared on each save, so a later change alerts again (E23).
# Pattern: BankDetailChangeNotifyJob. openspec/changes/distribution-payout-files/design.md (card ⑦, "Notifications")
class PayoutNotifyJob < ApplicationJob
  queue_as :default

  # The format or batch was deleted before the job ran: nothing to tell anyone
  discard_on ActiveRecord::RecordNotFound

  MODELS = { "format" => "PayoutFileFormat", "batch" => "PayoutBatch" }.freeze

  def perform(kind, id)
    model = MODELS.fetch(kind).constantize
    Chewy.strategy(:sidekiq) do
      record = model.find(id)
      # E22 — only the run that sets the stamp sends
      return unless claim(model, id)

      kind == "format" ? notify_format(record) : notify_batch(record)
    end
  end

  private

  def claim(model, id)
    model.where(id:, approvers_notified_at: nil).update_all(approvers_notified_at: Time.current, updated_at: Time.current) == 1
  end

  # H8 — every other approver who may confirm it
  def notify_format(format)
    # Already confirmed (e.g. only-approver self-confirm before the job ran): nothing to ask for
    return unless format.awaiting?

    msg = "Payout file format for #{format.fund.name} needs a second approver"
    recipients = approvers(format.fund, except_id: format.changed_by_id)
    return if recipients.empty?

    # One event for all of them; each recipient's email and bell is its own delivery (email_data names the recipient)
    PayoutFileNotifier.with(record: format, entity_id: format.entity_id, email_method: :format_needs_confirmation,
                            msg:).deliver_later(recipients)
  end

  # H24 — the other approvers who may change the fund, except the downloader
  def notify_batch(batch)
    msg = "Payout file downloaded for #{batch.capital_distribution.title} — #{batch.payments_count} payments, " \
          "#{Money.new(batch.total_cents, batch.currency).format}"
    recipients = approvers(batch.fund, except_id: batch.created_by_id)
    return if recipients.empty?

    PayoutFileNotifier.with(record: batch, entity_id: batch.entity_id, email_method: :batch_downloaded,
                            msg:).deliver_later(recipients)
  end

  # PayoutApprovers: approvers who may change the fund, never the person who acted. Its per-user FundPolicy check
  # reads each non-admin approver's access row (shared ApplicationPolicy#permissioned_employee?) — bounded by the
  # firm's few approvers, as in BankDetailChangeNotifyJob.
  def approvers(fund, except_id:)
    PayoutApprovers.for(fund, except_id:)
  end
end
