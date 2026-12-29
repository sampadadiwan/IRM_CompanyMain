# frozen_string_literal: true

# The one writer for the KYC document check's own data — the "agent keys" kept inside
# InvestorKyc#json_fields:
#   extraction_results — per-field / per-document results the form badges and report tab read
#   document_readings  — what the LLM read off each uploaded file, keyed by document label and file id
#   verification       — the state of the latest check run (running / checked / could_not_run), its run id,
#                        the fingerprint of what was compared, and who confirmed the send
#
# Why a separate writer (docs/kyc_doc_extractor/extract_before_form_verify_on_save.md, R1/R5/E14/E18):
# - json_fields is one column shared with the KYC's custom fields, so writing it from a record loaded
#   minutes earlier would wipe custom-field values saved meanwhile (V25). We re-read under a row lock
#   and change only the agent keys.
# - Written through InvestorKycUpdate, any json_fields change counts as "details edited after review"
#   and moves the KYC journey back (R1), and re-runs the staff custom-field format checks (R5).
#   update_columns skips the operation and the model callbacks: these keys are bookkeeping, not details.
class KycVerificationStore
  # update_request is not the check's own (KycUpdateRequest writes it), but must survive a form save in the same way
  AGENT_KEYS = %w[extraction_results document_readings verification update_request].freeze

  # Stores the result of a verify run (KycDocExtractorAgent#verify_saved_values).
  #
  # The confirmation and its history are taken from the row as it is now, not from the copy the job
  # loaded at its start — a send or re-open may have happened while the check ran.
  #
  # @param kyc [InvestorKyc]
  # @param run_id [String, nil] the run this result belongs to; nil (a direct call, e.g. a test) writes always
  # @param extraction_results [Array<Hash>]
  # @param document_readings [Hash]
  # @param result [Hash] state, checked_at, fields, fingerprint, errors
  # @return [Boolean] true when written (false: a newer run owns the result, E14)
  def self.finish_run(kyc, run_id:, extraction_results:, document_readings:, result:)
    change_verification(kyc, only_for_run: run_id,
                             also: { "extraction_results" => extraction_results, "document_readings" => document_readings }) do |stored|
      stored.slice("confirmed", "history", "run_id", "started_at").merge(result)
    end
  end

  # Merges attributes into the stored verification hash (e.g. the job marking a run could_not_run).
  #
  # @param kyc [InvestorKyc]
  # @param attrs [Hash{String => Object}]
  # @param only_for_run [String, nil] see .change_verification
  # @return [Boolean] true when written
  def self.merge_verification(kyc, attrs, only_for_run: nil)
    change_verification(kyc, only_for_run:) { |stored| stored.merge(attrs.stringify_keys) }
  end

  # Starts a check run: records it as running before the job is queued, so a page that loads before
  # the job starts (or a return visit) already shows "Checking your documents…".
  #
  # @param kyc [InvestorKyc]
  # @return [String] the new run id, carried by the job and by the saver's page URL (?verify_run=)
  def self.start_run(kyc)
    run_id = SecureRandom.hex(6)
    # Keep the confirmation history; everything about the previous run is replaced
    change_verification(kyc) do |stored|
      stored.slice("confirmed", "history").merge("state" => "running", "run_id" => run_id, "started_at" => Time.current.iso8601)
    end
    run_id
  end

  # A Submit on a form with no extraction rules: nothing to check, but the saver's page still needs a run id to
  # open the Send To Fund popup by (section 5.3, not_required). Recorded as "not_required" — if rules are added
  # later, the gate reads it as never checked (pending).
  #
  # @param kyc [InvestorKyc]
  # @return [String] the run id for ?verify_run=
  def self.record_unchecked_submit(kyc)
    run_id = SecureRandom.hex(6)
    merge_verification(kyc, { "run_id" => run_id, "state" => "not_required" })
    run_id
  end

  # Moves the last confirmation into the history list — the KYC was re-opened or updates were
  # requested, so the old "sent on … by …" no longer describes it (R6).
  #
  # @param kyc [InvestorKyc]
  # @return [Boolean] true when there was a confirmation to move
  def self.archive_confirmation(kyc)
    change_verification(kyc) do |stored|
      # Never sent through Send To Fund: nothing to move
      next if stored["confirmed"].blank?

      stored.except("confirmed").merge("history" => Array(stored["history"]) + [stored["confirmed"]])
    end
  end

  # The one place that writes. Reads the stored verification hash, changes it and writes it back, all under the
  # row's lock: a send, a re-open and a finishing check can overlap, and a copy read before the lock would put
  # the other one's old state back (e.g. "running" over a finished result).
  #
  # @param kyc [InvestorKyc] only its id is used: the row is read again, as the caller's copy may be old
  # @param only_for_run [String, nil] when given, write only if this is still the current run — a newer Save
  #   started another check, so this result is about older values (E14)
  # @param also [Hash{String => Object}] other agent keys to write with it
  # @yieldparam stored [Hash] the verification hash as it is in the DB now
  # @yieldreturn [Hash, nil] the new verification hash; nil writes nothing
  # @return [Boolean] true when written
  def self.change_verification(kyc, only_for_run: nil, also: {})
    written = false
    InvestorKyc.transaction do
      # A fresh copy, locked: the caller's object may carry unsaved changes, and lock! refuses those
      fresh  = InvestorKyc.lock.find(kyc.id)
      fields = (fresh.json_fields || {}).dup
      stored = fields["verification"] || {}
      # A newer run owns the result now: drop this one
      next if only_for_run.present? && stored["run_id"] != only_for_run

      changed = yield(stored)
      next if changed.nil?

      # Only the check's own keys change: the KYC's custom fields in the same column stay as they are
      fresh.update_columns(json_fields: fields.merge(also).merge("verification" => changed))
      written = true
    end
    written
  end
  private_class_method :change_verification
end
