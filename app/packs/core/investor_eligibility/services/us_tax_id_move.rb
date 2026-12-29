# Moves US tax IDs typed into PAN, in plain text, to the encrypted tax_id (us-spv-investor-onboarding, design D9, H16).
# Run through bin/rails us_tax_ids:move. Reports ids and counts only, never a value. Safe to run again: a moved KYC has
# no PAN left to move.
class UsTaxIdMove
  class Refused < StandardError; end

  INDIAN_PAN = /\A[A-Z]{5}\d{4}[A-Z]\z/i
  BATCH = 500

  # @param execute [Boolean] false only counts
  def initialize(execute: false, out: $stdout)
    @execute = execute
    @out = out
    @counts = Hash.new(0)
    @moved_ids = []
  end

  # @return [Hash] counts: :moved, :conflicts, :indian_pans, :audits, :notifications
  def call
    raise Refused, "US site only: this server keeps the PAN" unless InvestorKyc.us_tax_id?

    # Every KYC with something in PAN, deleted ones too: their number is just as readable
    InvestorKyc.unscoped.where.not(PAN: [nil, ""]).select(:id, :PAN, :tax_id).in_batches(of: BATCH) do |batch|
      batch.each { |kyc| move(kyc) }
    end
    add_kycs_moved_before
    clear_history
    move_notification_passwords
    reindex
    @out.puts summary
    @counts
  end

  private

  def move(kyc)
    number = InvestorKyc.normalize_value_for(:tax_id, kyc.PAN)
    # A real Indian PAN on a US KYC is not a US tax ID: a person decides
    return skip(:indian_pans, kyc) if kyc.PAN.strip.match?(INDIAN_PAN)
    return skip(:conflicts, kyc) if kyc.tax_id.present? && kyc.tax_id != number

    @counts[:moved] += 1
    @moved_ids << kyc.id
    # Straight to the columns: no validation, callback, audit row or registry check of a number that did not change
    InvestorKyc.unscoped.where(id: kyc.id).update_all(tax_id: number, PAN: nil) if @execute
  end

  def skip(reason, kyc)
    @counts[reason] += 1
    @out.puts "  KYC #{kyc.id}: left alone (#{reason == :conflicts ? 'its tax ID is already a different number' : 'looks like an Indian PAN'})"
  end

  # A run stopped after the numbers were moved left their old copies behind: a KYC with a tax ID and no PAN is cleaned
  # (and indexed) again, so running the task once more finishes the job
  def add_kycs_moved_before
    @moved_ids |= InvestorKyc.unscoped.where.not(tax_id: nil).where(PAN: [nil, ""]).ids
  end

  # The old copies: the KYC's history, what the AI reader kept of it, and Document Checks results
  def clear_history
    @moved_ids.each_slice(BATCH) do |ids|
      Audited::Audit.where(auditable_type: "InvestorKyc", auditable_id: ids).find_each do |audit|
        changes = audit.audited_changes
        next unless changes.is_a?(Hash) && changes["PAN"].present? && changes["PAN"] != "[FILTERED]"

        @counts[:audits] += 1
        audit.update_column(:audited_changes, changes.merge("PAN" => "[FILTERED]")) if @execute
      end
      next unless @execute

      DocCheckResult.where(field_name: "PAN", doc_check_run_id: DocCheckRun.where(record_type: "InvestorKyc", record_id: ids).select(:id))
                    .update_all(doc_value: nil, record_value: nil, explanation: nil)
      InvestorKyc.unscoped.where(id: ids).select(:id, :json_fields).each { |kyc| clear_readings(kyc) }
    end
  end

  def clear_readings(kyc)
    fields = kyc.json_fields
    return unless fields.is_a?(Hash) && (fields.key?("extraction_results") || fields.key?("document_readings"))

    # document_readings is only a cache of what was read off the files, so it is dropped whole
    fields = fields.except("document_readings")
    fields["extraction_results"] = Array(fields["extraction_results"]).grep(Hash).reject { |result| result["target_field"] == "PAN" }
    kyc.update_column(:json_fields, fields)
  end

  # A PDF whose password is the KYC's PAN would otherwise be sent with none
  def move_notification_passwords
    CustomNotification.where("attachment_password LIKE ?", "%investor_kyc.PAN").find_each do |notification|
      @counts[:notifications] += 1
      notification.update_column(:attachment_password, notification.attachment_password.sub(/PAN\z/, "tax_id")) if @execute
    end
  end

  # The search index still holds the old PAN
  def reindex
    return unless @execute && @moved_ids.any?

    @moved_ids.each_slice(BATCH) { |ids| InvestorKycIndex.import(ids) } unless Rails.env.test?
  end

  def summary
    "#{@execute ? 'Moved' : 'Dry run: would move'} #{@counts[:moved]} tax IDs, clearing them in #{@counts[:audits]} history rows; " \
      "#{@counts[:notifications]} notification passwords. Left alone: #{@counts[:conflicts]} conflicts, #{@counts[:indian_pans]} Indian PANs."
  end
end
