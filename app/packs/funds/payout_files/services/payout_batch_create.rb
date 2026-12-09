# frozen_string_literal: true

# ⑥ Download Payout File: under the distribution's row lock, re-check the format and the payments, write the file,
# and record Batch #n holding those payments, with the exact file. Any failure records nothing. After commit: the
# "data exported" security event and the approvers' alert.
# openspec/changes/distribution-payout-files/design.md (card ⑥); lld "Method Contracts" › PayoutBatchCreate
# Worked examples H17, H19, E41, E42, E62, E63, E66, X22, X23, X25, X26 — business-rules.md § 3, § 6
#
# ctx in:  capital_distribution:, user:, effective_date: (Date or ISO string), preview_at: (Time or nil)
# ctx out: batch:, file: ({bytes:, file_name:, content_type:}); on failure error:
class PayoutBatchCreate < Trailblazer::Operation
  step :validate_date
  step :create_batch
  left :log_failure
  step :record_event
  step :enqueue_notify

  # X23, E41 — today or later
  def validate_date(ctx, effective_date:, **)
    date = effective_date.is_a?(Date) ? effective_date : Date.iso8601(effective_date.to_s)
    ctx[:effective_date] = date
    return true if date >= Date.current

    ctx[:error] = "Effective date can't be in the past"
    false
  rescue Date::Error
    ctx[:error] = "Effective date is not a valid date"
    false
  end

  # Lock → check → write → save, in one transaction: two downloads can't hold the same payments (E62, E63)
  def create_batch(ctx, capital_distribution:, user:, effective_date:, **)
    ActiveRecord::Base.transaction do
      capital_distribution.lock!
      # Batch numbers run per distribution from 1 (E66); read under the lock, so two downloads can't take the same one
      ctx[:number] = PayoutBatch.where(capital_distribution_id: capital_distribution.id).maximum(:number).to_i + 1
      format, result = lock_and_check(ctx, capital_distribution)
      raise ActiveRecord::Rollback unless result

      ctx[:file] = write_file(ctx, format, result, capital_distribution, effective_date)
      raise ActiveRecord::Rollback unless ctx[:file]

      ctx[:batch] = save_batch(ctx, format, result, capital_distribution, user, effective_date)
      raise ActiveRecord::Rollback unless ctx[:batch]
    end
    discard_stored_file(ctx) unless ctx[:batch]
    ctx[:batch].present?
  rescue ActiveRecord::RecordNotUnique
    # E62 backstop — the unique (distribution, number) index caught a second batch with the same number
    discard_stored_file(ctx)
    ctx[:batch] = nil
    ctx[:error] = just_created_message(capital_distribution, since: ctx[:preview_at] || 1.minute.ago) || "Nothing ready to pay"
    false
  end

  # H19, E65 — never fails the download
  def record_event(_ctx, batch:, user:, capital_distribution:, **)
    SecurityEvents.record("data.exported", user:, details: { what: "payout_batches#download", name: "#{batch} — #{capital_distribution.title}" })
    true
  end

  # H24 — the approvers' alert, once the batch is committed
  def enqueue_notify(_ctx, batch:, **)
    ActiveRecord.after_all_transactions_commit { PayoutNotifyJob.perform_later("batch", batch.id) }
    true
  end

  def log_failure(ctx, capital_distribution:, **)
    Rails.logger.info { "PayoutBatchCreate refused for capital_distribution #{capital_distribution.id}: #{ctx[:error]}" }
    false
  end

  private

  # X25 — the format must still be active; then what is ready now (it may differ from the preview, E42)
  def lock_and_check(ctx, distribution)
    format = PayoutFileFormat.for_fund(distribution.fund)
    unless format&.active?
      ctx[:error] = format ? PayoutBatchPolicy::REFUSALS[:awaiting] : PayoutBatchPolicy::REFUSALS[:no_format]
      return nil
    end

    result = PayoutEligibility.call(distribution, format)
    unless result.ready?
      # E62, E63 — a batch made since this user's preview took the payments: say who, so they refresh
      ctx[:error] = just_created_message(distribution, since: ctx[:preview_at]) || "Nothing ready to pay"
      return nil
    end
    [format, result]
  end

  def write_file(ctx, format, result, distribution, effective_date)
    PayoutFileWriter.for(format).write(rows: result.ready, format:, effective_date:, batch_number: ctx[:number],
                                       distribution:, now: Time.current)
  rescue BankTemplateWriter::Unreadable => e
    # X24 — the stored template can't be read: the user uploads it again; developers are told
    ExceptionNotifier.notify_exception(e, data: { capital_distribution_id: distribution.id, what: "PayoutBatchCreate#write_file" })
    ctx[:error] = "Couldn't write the file: #{e.message}"
    nil
  rescue StandardError => e
    # A writer bug (a NACHA line of the wrong length, a template writer error): the message never holds file content
    # (account numbers); developers get the details, and nothing is recorded
    ExceptionNotifier.notify_exception(e, data: { capital_distribution_id: distribution.id, what: "PayoutBatchCreate#write_file" })
    ctx[:error] = "Couldn't write the file — nothing was recorded. Our team has been told."
    nil
  end

  # H17 — the batch, a snapshot of each payment (last 4 of the account only), and the exact file
  def save_batch(ctx, format, result, distribution, user, effective_date)
    file = ctx[:file]
    batch = PayoutBatch.new(entity_id: distribution.entity_id, fund_id: distribution.fund_id, capital_distribution: distribution,
                            number: ctx[:number], kind: format.kind, status: "open", effective_date:,
                            payments_count: result.ready.size, total_cents: result.ready_total_cents,
                            currency: distribution.fund.currency, file_name: file[:file_name],
                            format_version: format.current_version, created_by: user)
    batch.file_attacher.attach(StringIO.new(file[:bytes]), metadata: { "filename" => file[:file_name], "mime_type" => file[:content_type] })
    # Uploaded already: if anything below fails the transaction rolls back, and this copy is deleted (discard_stored_file)
    ctx[:stored_file] = batch.file
    batch.save!
    now = Time.current
    PayoutBatchItem.insert_all!(result.ready.map do |row|
      { payout_batch_id: batch.id, capital_distribution_payment_id: row.payment_id, investor_kyc_id: row.kyc_id,
        investor_name: row.investor_name, routing_number: row.routing, account_last4: row.account.last(4),
        amount_cents: row.amount_cents, sec_code: format.nacha? ? row.sec_code : nil, created_at: now }
    end)
    batch
  rescue ActiveRecord::RecordNotUnique
    raise
  rescue StandardError => e
    # X26 — storage or database failure: nothing is recorded; developers are told, the user may retry
    ExceptionNotifier.notify_exception(e, data: { capital_distribution_id: distribution.id, what: "PayoutBatchCreate#save_batch" })
    ctx[:error] = "Couldn't save the payout file — nothing was recorded, try again"
    nil
  end

  # A failed save leaves no copy of the bank file (full account numbers) that no batch points at
  def discard_stored_file(ctx)
    ctx.delete(:stored_file)&.delete
  rescue StandardError => e
    Rails.logger.error { "PayoutBatchCreate could not delete an unsaved payout file: #{e.class}" }
  end

  def just_created_message(distribution, since: nil)
    scope = PayoutBatch.where(capital_distribution_id: distribution.id, status: "open")
    scope = scope.where(created_at: since..) if since
    newest = scope.includes(:created_by).order(number: :desc).first
    return nil if newest.nil? || since.nil?

    "#{newest} was just created by #{newest.created_by&.full_name || 'someone else'} — refresh to see what is left"
  end
end
