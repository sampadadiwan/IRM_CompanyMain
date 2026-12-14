# One registration or update attempt for a CKYC identity (design ⑧, D7). Append-only: a rejected or
# failed attempt stays as it was and a resubmission is a new row (X18). At most one row per identity
# is in progress (IN_PROGRESS) at a time, across every KYC that shares the identity (E34, E35).
#
#   waiting_to_send -> submitted -> registered | updated | rejected | failed
#                               \-> awaiting_decision -> submitted (decision sent) | failed (deadline)
#
# CkycSubmitJob sends it; CkycStatusPollJob reads Digio's /customer status and calls
# apply_digio_status!, which maps Digio's status onto ours and mirrors it onto the identity.
class CkycSubmission < ApplicationRecord
  KINDS = %w[registration update].freeze
  STATUSES = %w[waiting_to_send submitted awaiting_decision registered updated rejected failed].freeze
  IN_PROGRESS = %w[waiting_to_send submitted awaiting_decision].freeze
  TERMINAL = %w[registered updated rejected failed].freeze

  # Sending is retried this many times while the service can't be reached (X17)
  MAX_SEND_ATTEMPTS = 5

  # Digio's customer status -> ours (design ⑧ table)
  DIGIO_SUBMITTED = %w[INIT PROCESSING UPLOAD_PENDING AWAITING_RESPONSE EXCEPTION APPROVED].freeze
  DIGIO_REJECTED = %w[VALIDATION_ERROR REJECTED].freeze
  DIGIO_FAILED = %w[FAILURE FAILED].freeze
  DIGIO_DECISION = "AWAITING_DECISION_REQUEST".freeze
  DIGIO_SUCCESS = "SUCCESS".freeze
  CONFIRM_MATCH_NOTE = "Matched to an existing registry record".freeze
  NO_CHANGES_NOTE = "No changes to send".freeze
  # How the service says an update found nothing to change (assumption A46, to confirm in the UAT spike)
  NO_CHANGES = /no (changes?|difference|modification)/i
  NO_DECISION_NOTE = "No decision within 15 days".freeze
  AWAITING_NUMBER_NOTE = "Registered by CKYC; waiting for the CKYC number".freeze

  # Identity status shown on the list (CkycIdentity::STATUSES) for each submission status
  IDENTITY_STATUS = {
    "waiting_to_send" => "waiting_to_send", "submitted" => "in_progress", "awaiting_decision" => "awaiting_decision",
    "registered" => "registered", "updated" => "registered", "rejected" => "rejected", "failed" => "failed"
  }.freeze

  LABELS = {
    "waiting_to_send" => "Waiting to send", "submitted" => "Submitted · Awaiting registry",
    "awaiting_decision" => "Possible duplicate", "registered" => "Registered", "updated" => "Updated",
    "rejected" => "Rejected", "failed" => "Failed"
  }.freeze

  belongs_to :entity
  belongs_to :ckyc_identity
  attr_readonly :entity_id, :ckyc_identity_id, :investor_kyc_id, :kind
  belongs_to :investor_kyc
  belongs_to :submitted_by, class_name: "User", optional: true
  belongs_to :decided_by, class_name: "User", optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }

  scope :in_progress, -> { where(status: IN_PROGRESS) }
  # Rows the poll job should look at now: retries of unsent ones, and submitted ones
  scope :due_for_poll, -> { where(status: %w[waiting_to_send submitted]).where(next_poll_at: ..Time.current) }

  def in_progress? = IN_PROGRESS.include?(status)
  def terminal? = TERMINAL.include?(status)
  def label = LABELS.fetch(status, status.humanize)
  def update? = kind == "update"

  # Appends redacted client calls to the stored log
  def log_calls!(calls)
    return if calls.blank?

    update_column(:response_log, Array(response_log) + calls.map(&:as_json))
  end

  # ── Sending (CkycSubmitJob) ──

  def mark_submitted!(reference_id: nil, note: nil)
    transition!("submitted", digio_reference_id: reference_id.presence || digio_reference_id, submitted_at: submitted_at || Time.current,
                             next_poll_at: next_poll_time, remarks: note || remarks)
  end

  # The service could not be reached; tried again on a later poll tick, failed after MAX_SEND_ATTEMPTS
  def send_failed!(message)
    tries = attempts + 1
    if tries >= MAX_SEND_ATTEMPTS
      transition!("failed", attempts: tries, remarks: "Sending to the CKYC service failed #{tries} times. #{message}".strip)
    else
      update!(attempts: tries, next_poll_at: Time.current + (5.minutes * (2**(tries - 1))), remarks: message)
    end
  end

  def reject!(message)
    transition!("rejected", remarks: message)
  end

  # ── Possible duplicates (Ckyc::DecideMatch, CkycDecisionExpiryJob) ──

  def awaiting_decision? = status == "awaiting_decision"

  def match_records
    Array(matches.is_a?(Hash) ? matches["probable_match_record"] : nil)
  end

  def applicant
    matches.is_a?(Hash) ? matches["applicants_record"].to_h : {}
  end

  # The decision went through: back to waiting for the registry (CM and NM both end in a later
  # SUCCESS or REJECTED). The other people's photographs are not kept once decided.
  def decided!(decision:, user:, ckyc_number: nil)
    kept = matches.is_a?(Hash) ? matches.merge("probable_match_record" => match_records.map { |m| m.except("photograph") }) : matches
    transition!("submitted", decision:, decided_by: user, decided_at: Time.current, matches: kept, next_poll_at: 5.minutes.from_now,
                             result_ckyc_number: ckyc_number || result_ckyc_number)
  end

  def decision_expired!
    transition!("failed", remarks: NO_DECISION_NOTE)
  end

  # ── Status (CkycStatusPollJob) ──

  # Maps Digio's /customer answer onto this submission. A terminal submission is never changed (E36);
  # a status we don't know leaves it as it is, logged (E40).
  def apply_digio_status!(body)
    return :terminal if terminal?

    digio = body["status"].to_s.upcase
    update_columns(digio_status: digio.first(40), updated_at: Time.current)
    number = ckyc_number_in(body)
    remarks_text = remarks_in(body)

    if digio == DIGIO_SUCCESS && !update? && (number || result_ckyc_number).blank?
      # Registered, but the number isn't in this answer: a registration without one would look unregistered
      # and offer Register again, so it stays submitted until a later poll carries the number (A52)
      Rails.logger.warn("CKYC submission #{id}: SUCCESS without a CKYC number; polling again")
      update!(remarks: AWAITING_NUMBER_NOTE, next_poll_at: next_poll_time)
      return :awaiting_number
    elsif digio == DIGIO_SUCCESS
      transition!(update? ? "updated" : "registered", result_ckyc_number: number || result_ckyc_number,
                                                      remarks: success_note(remarks_text))
    # Rejected and failed win over a confirm-match flag: a matched submission can still end there
    elsif DIGIO_REJECTED.include?(digio)
      transition!("rejected", remarks: remarks_text.presence || "Rejected by the registry")
    elsif DIGIO_FAILED.include?(digio)
      transition!("failed", remarks: remarks_text.presence || "The registry could not complete the submission")
    elsif confirm_match?(body)
      # E37: the registry found the person itself; Digio carries on as a modification of that record and
      # ends at SUCCESS with its number (guide 6.8), so we keep polling
      update!(remarks: CONFIRM_MATCH_NOTE, result_ckyc_number: number || result_ckyc_number, next_poll_at: next_poll_time)
      return :confirm_match
    elsif digio == DIGIO_DECISION
      transition!("awaiting_decision", decision_deadline_on: decision_deadline(body))
    elsif DIGIO_SUBMITTED.include?(digio)
      update!(next_poll_at: next_poll_time)
      return :unchanged
    else
      Rails.logger.warn("CKYC submission #{id}: unknown Digio status #{digio.inspect}; left as #{status}")
      update!(next_poll_at: next_poll_time)
      return :unknown
    end
    status.to_sym
  end

  # Polls back off as a submission ages: every 5 minutes for the first hour, then every 30 minutes, then
  # every 2 hours (Digio itself polls CERSAI on a 2 -> 30 minute backoff)
  def next_poll_time(now = Time.current)
    age = now - (submitted_at || created_at || now)
    now + if age < 1.hour then 5.minutes
          elsif age < 1.day then 30.minutes
          else 2.hours
          end
  end

  private

  # Every status change goes through here: it stamps finish times and mirrors the identity, and tells
  # the submitter when the submission ends or needs a decision (H21, H28)
  def transition!(new_status, **attrs)
    previous = status
    attrs[:finished_at] = Time.current if TERMINAL.include?(new_status)
    attrs[:next_poll_at] = nil if TERMINAL.include?(new_status) || new_status == "awaiting_decision"
    update!(attrs.merge(status: new_status))
    sync_identity!
    notify_submitter if previous != new_status && (TERMINAL.include?(new_status) || new_status == "awaiting_decision")
  end

  def sync_identity!
    attrs = { ckyc_status: IDENTITY_STATUS.fetch(status), current_submission_id: id }
    # The person gets a number only when the registry finishes with it: a number noted along the way (a
    # confirmed match, a "This one" decision) must not mark them registered if the submission then fails
    attrs[:ckyc_number] = result_ckyc_number if result_ckyc_number.present? && %w[registered updated].include?(status)
    # A failed update leaves the person registered: only the attempt failed
    attrs[:ckyc_status] = "registered" if update? && %w[rejected failed].include?(status) && ckyc_identity.ckyc_number.present?
    ckyc_identity.update!(attrs)
  end

  def notify_submitter
    return if submitted_by.nil?

    CkycSubmissionNotifier.with(record: self, entity_id:).deliver_later(submitted_by)
  end

  def confirm_match?(body)
    [body["record_status"], body["status"], body["sub_status"]].compact.map { |v| v.to_s.upcase }.include?("CONFIRM_MATCH")
  end

  def success_note(remarks_text)
    return CONFIRM_MATCH_NOTE if remarks == CONFIRM_MATCH_NOTE
    return remarks_text if remarks == AWAITING_NUMBER_NOTE
    return NO_CHANGES_NOTE if update? && remarks_text.to_s.match?(NO_CHANGES)

    remarks_text
  end

  def ckyc_number_in(body)
    (body["ckyc_no"] || body["ckyc_number"] || body.dig("data", "ckyc_no")).to_s.presence
  end

  def remarks_in(body)
    text = body["remarks"] || body["error_message"] || body["message"] || Array(body["errors"]).join("; ")
    text.to_s.strip.presence&.truncate(1000)
  end

  def decision_deadline(body)
    days = body["expiring_in"].to_i
    Time.zone.today + (days.positive? ? days : 15).days
  end
end
