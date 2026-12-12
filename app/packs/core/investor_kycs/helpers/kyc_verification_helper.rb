# frozen_string_literal: true

# The words of the KYC document check's status bar and popups (investor_kycs/_verification_bar and the
# modals it renders). One place, so the bar, the popups and a return visit all say the same thing.
# docs/kyc_doc_extractor/extract_before_form_verify_on_save.md sections 5.3 (bar) and 5.5 (popups)
module KycVerificationHelper
  # Bootstrap alert tone and Tabler icon for each state of KycVerificationGate#state
  VERIFICATION_TONES = {
    running: %w[info ti-loader-2], clean: %w[success ti-circle-check], issues: %w[warning ti-alert-triangle],
    could_not_run: %w[warning ti-alert-triangle], out_of_date: %w[info ti-refresh-alert],
    pending: %w[info ti-info-circle], not_required: %w[secondary ti-info-circle],
    sent: %w[success ti-send], sent_acknowledged: %w[success ti-send]
  }.freeze

  # The bar's tone, icon, message and next step.
  #
  # @param gate [KycVerificationGate]
  # @param investor_facing [Boolean] "your documents" for the investor, "the documents" for the fund's staff
  # @return [Hash] { tone:, icon:, message:, next_step: } — message nil when the state needs no line (not_required)
  def verification_bar_text(gate, investor_facing:)
    tone, icon = VERIFICATION_TONES.fetch(gate.state, %w[secondary ti-info-circle])
    message, next_step = verification_bar_lines(gate, investor_facing)
    # Fund staff: a check run after the send (they edited the KYC) shows under the "Sent" line — the investor's
    # bar keeps saying only "Sent on …" (R10)
    message = [message, verification_recheck_line(gate)].compact.join(" · ") if gate.sent? && !investor_facing
    # Missing details come before anything else: nothing can be sent until they are filled in (R4)
    if gate.missing_for(investor: investor_facing).any? && !gate.sent? && gate.state != :running
      next_step = investor_facing ? "Next step: complete the form and Submit KYC." : "Next step: complete the form and Save."
    end
    { tone:, icon:, message:, next_step: }
  end

  # The label of the send button: the investor sends; the fund's staff mark it submitted for them (D-K)
  def send_to_fund_label(investor_facing)
    investor_facing ? "Send To Fund" : "Mark as Submitted"
  end

  # One issue as a sentence, e.g. "PAN does not match CML"
  def verification_issue_text(issue)
    "#{issue[:subject]} #{issue[:reason]}"
  end

  # Where to fix each kind of issue (the Issues found popup)
  VERIFICATION_FIXES = {
    "Mismatch" => "Check the value on the form, correct it if needed, and Submit KYC again.",
    "Invalid Doc" => "Upload the right document on the form and Submit KYC again.",
    "Stale Doc" => "Upload a more recent copy on the form and Submit KYC again."
  }.freeze

  # Where to fix an issue (the Issues found popup)
  def verification_issue_fix(issue)
    VERIFICATION_FIXES[issue[:kind]]
  end

  # What a send's check_state means to the fund, when the documents were not known to be clean at the time
  VERIFICATION_UNCHECKED_SENDS = {
    "could_not_run" => "The document check could not finish before it was sent",
    "out_of_date" => "Details or documents changed after the last document check",
    "pending" => "The documents were not checked before it was sent",
    "running" => "The document check had not finished when it was sent"
  }.freeze

  # The document check's result at the time of one send (the Extraction Report tab's list of sends)
  def verification_send_check(confirmation)
    case confirmation["check_state"]
    when "clean" then "No issues"
    when "issues" then "Issues found"
    when "not_required" then "No checks for this form"
    else VERIFICATION_UNCHECKED_SENDS[confirmation["check_state"]] || "Not recorded"
    end
  end

  # The date a KYC was sent: when it was confirmed through Send To Fund, else its submitted date
  def verification_sent_on(gate)
    at = gate.confirmation&.dig("at").presence
    time = at ? Time.zone.parse(at) : gate.kyc.submitted_at
    time ? l(time.to_date) : nil
  end

  private

  # "Re-checked 14 Dec after an edit — 1 issue: PAN does not match CML", when the latest check ran after the send
  def verification_recheck_line(gate)
    sent_at = gate.confirmation&.dig("at").presence&.then { |at| Time.zone.parse(at) } || gate.kyc.submitted_at
    return nil unless sent_at && gate.checked_at && gate.checked_at > sent_at && gate.verification["state"] == "checked"

    issues = gate.issues
    found = issues.any? ? "#{pluralize(issues.size, 'issue')}: #{issues.map { |i| verification_issue_text(i) }.join(' · ')}" : "no issues"
    "Re-checked #{l(gate.checked_at.to_date)} after an edit — #{found}"
  end

  # [message, next step] for each state
  def verification_bar_lines(gate, investor_facing)
    yours = investor_facing ? "your" : "the"
    checked_on = gate.checked_at ? l(gate.checked_at.to_date) : nil
    case gate.state
    when :running
      ["Checking #{yours} documents…", "You can leave this page; the result will be here when you come back."]
    when :clean
      ["Documents checked on #{checked_on} — no issues.",
       investor_facing ? "Next step: send your KYC to the fund." : "Next step: mark the KYC as submitted when it is complete."]
    when :issues
      count = gate.issues.size
      ["We found #{count} #{'issue'.pluralize(count)} on #{checked_on}: #{gate.issues.map { |i| verification_issue_text(i) }.join(' · ')}.",
       "Next step: fix #{count == 1 ? 'it' : 'them'} and #{investor_facing ? 'Submit KYC again' : 'Save'}, or send anyway."]
    when :could_not_run
      ["We could not finish checking #{yours} documents.", "Next step: check again, or send — the fund team will check them."]
    when :out_of_date
      ["#{investor_facing ? 'Your' : 'The'} details or documents changed after the last check.",
       investor_facing ? "Next step: Submit KYC from the form, or press Check again." : "Next step: press Check again."]
    when :pending
      ["#{investor_facing ? 'Your' : 'The'} documents have not been checked yet.",
       investor_facing ? "Next step: Submit KYC from the form, or press Check again." : "Next step: press Check again."]
    when :sent
      ["Sent to the fund on #{verification_sent_on(gate)}.", nil]
    when :sent_acknowledged
      issues = Array(gate.confirmation["issues"])
      with = " with #{issues.size} acknowledged #{'issue'.pluralize(issues.size)}: #{issues.join(' · ')}" if issues.any?
      # Sent without a clean check: say so, or it would read like a KYC whose documents were fine (D-C)
      unchecked = VERIFICATION_UNCHECKED_SENDS[gate.confirmation["check_state"]]
      ["Sent on #{verification_sent_on(gate)}#{with}.#{" #{unchecked}." if unchecked}", nil]
    when :not_required
      # No rules for this form: nothing to check, only the next step
      [nil, investor_facing ? "Next step: send your KYC to the fund." : "Next step: mark the KYC as submitted when it is complete."]
    else
      [nil, nil]
    end
  end
end
