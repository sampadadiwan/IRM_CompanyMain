# frozen_string_literal: true

# ⑦ Approver alert for payout files, sent at most once: "batch" — a payout file was downloaded (H24).
# (The "format needs a second approver" alert went with that confirmation, removed 2026-12-09.)
# Claimed with a conditional UPDATE on approvers_notified_at before anything is sent, so a Sidekiq retry or a second
# run sends nothing twice (E22).
# Pattern: BankDetailChangeNotifyJob. openspec/changes/distribution-payout-files/design.md (card ⑦, "Notifications")
class PayoutNotifyJob < ApplicationJob
  queue_as :default

  # The batch was deleted before the job ran: nothing to tell anyone
  discard_on ActiveRecord::RecordNotFound

  MODELS = { "batch" => "PayoutBatch" }.freeze

  def perform(kind, id)
    # A "format" job queued before the second-approver alert was removed (2026-12-09) has nothing left to ask for
    model_name = MODELS[kind]
    return if model_name.nil?

    model = model_name.constantize
    Chewy.strategy(:sidekiq) do
      record = model.find(id)
      # E22 — only the run that sets the stamp sends
      return unless claim(model, id)

      notify_batch(record)
    end
  end

  private

  def claim(model, id)
    model.where(id:, approvers_notified_at: nil).update_all(approvers_notified_at: Time.current, updated_at: Time.current) == 1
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
