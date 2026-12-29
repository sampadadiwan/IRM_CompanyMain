# frozen_string_literal: true

# Answers, for one KYC, everything the "verify on save / Send To Fund" flow needs to know:
#   - is the KYC document extractor active for this entity (flag AND an enabled agent, V14)
#   - the state of the document check (running, checked, could not run, out of date…)
#   - the issues it found (Invalid Doc, Mismatch, Stale Doc) and the notes (Partial Match)
#   - the required details still missing on the form (R4)
#   - whether Send To Fund is allowed, and whether it needs the typed "confirm"
#   - which popup the saver's page opens when a run finishes
#
# The status bar, both popups, the show page button and InvestorKycsController#send_to_fund all ask this
# one object, so the screen and the server can never disagree (design decision 3).
# Design: docs/kyc_doc_extractor/extract_before_form_verify_on_save.md (sections 5.2–5.5, 12)
class KycVerificationGate
  # A run still "running" after this long is treated as dead (Sidekiq restart, crash): E16, R13
  STUCK_AFTER = 5.minutes

  # The issues that make Send To Fund ask for the typed "confirm". Partial Match is only a note (D-A)
  ISSUE_KINDS = ["Invalid Doc", "Mismatch", "Stale Doc"].freeze

  # The states at the time of sending (confirmation's check_state) that mean nobody knew the documents were clean
  UNCHECKED_STATES = %w[pending running out_of_date could_not_run].freeze

  # The flag on the entity AND an enabled agent record. The doc-first wizard used to check only the
  # flag, so a flag left on with the agent switched off hid the checkbox while no check could run (E4).
  #
  # @param entity [Entity]
  # @return [Boolean]
  def self.extractor_active?(entity)
    return false if entity.nil?

    entity.support_agents.kyc_doc_extractor_agent? &&
      entity.agents.exists?(agent_type: "KycDocExtractorAgent", enabled: true)
  end

  # A stable hash of what a check compared: the KYC's values for the rule fields, and the file id of
  # every document. Stored with the result by the agent (from the values it actually compared, E19);
  # recomputed here from the DB. Different → the KYC changed after the check → :out_of_date.
  #
  # @param values [Hash{String => String}] field => value
  # @param documents [Hash{String => String}] document label => file id
  # @return [String]
  def self.fingerprint_of(values, documents)
    payload = { "values" => values.transform_values { |v| v.to_s.strip }.sort.to_h,
                "documents" => documents.transform_values(&:to_s).sort.to_h }
    Digest::SHA256.hexdigest(payload.to_json)
  end

  # Document label => file id, for every uploaded document of the KYC (R12: an added, replaced or removed
  # document — with or without extraction rules — changes it).
  #
  # @param documents [Enumerable<Document>]
  # @return [Hash{String => String}]
  def self.document_ids(documents)
    documents.each_with_object({}) do |doc, ids|
      label = doc.name.to_s.strip
      file_id = doc.file&.id
      # A document row without a file has nothing to check
      next if label.blank? || file_id.blank?

      # Two documents with one label: keep both ids so replacing either one is noticed
      ids[label] = [ids[label], file_id].compact.join(",")
    end
  end

  attr_reader :kyc

  def initialize(kyc)
    @kyc = kyc
  end

  def extractor_active?
    return @extractor_active if defined?(@extractor_active)

    @extractor_active = self.class.extractor_active?(kyc.entity)
  end

  # The stored verification hash written by KycVerificationStore and the agent
  def verification
    kyc.json_fields&.dig("verification") || {}
  end

  def run_id
    verification["run_id"]
  end

  def checked_at
    time = verification["checked_at"].presence
    Time.zone.parse(time) if time
  end

  # Who confirmed the last send, when, and which issues they acknowledged
  def confirmation
    verification["confirmed"]
  end

  # The entity's enabled KYC doc extractor agent (nil when there is none)
  def agent
    return @agent if defined?(@agent)

    @agent = kyc.entity&.agents&.find_by(agent_type: "KycDocExtractorAgent", enabled: true)
  end

  # The extraction rules for this KYC's form type (empty: nothing to check — :not_required)
  def rules
    @rules ||= begin
      rules = agent&.json_fields&.dig("extraction_rules", kyc.form_type_id.to_s)
      # The rules the agent runs (KycDocExtractorAgent#rules_for)
      InvestorKyc.without_tax_id_rules(rules.is_a?(Array) ? rules : [])
    end
  end

  # The state of the document check, in the order the status bar needs it:
  #   :not_active       — extractor off: today's flow, no bar, no Send To Fund
  #   :sent / :sent_acknowledged — submitted (:sent_acknowledged: with issues, or without a finished check)
  #   :not_required     — extractor on, but no rules for this form type
  #   :pending          — never checked (or re-extracted since)
  #   :running          — a check is under way
  #   :could_not_run    — the job failed, an LLM call failed, or it is stuck (E8, E16)
  #   :out_of_date      — the KYC changed after the check (E7, E19)
  #   :issues / :clean  — the result, with freshness re-done against today (R7)
  #
  # @return [Symbol]
  def state
    @state ||= compute_state
  end

  # True while the KYC has been sent (completed by the investor, or verified)
  def sent?
    kyc.submission_completed? || kyc.submission_verified?
  end

  # The issues the check found, worst first, names only — never the values read (V19).
  # Freshness is re-done against today, so a document that crossed its age limit after a clean check
  # shows up here without a new run (R7).
  #
  # @return [Array<Hash>] { kind:, subject:, reason: }
  def issues
    @issues ||= results.flat_map { |result| issues_in(result) }.uniq { |i| [i[:kind], i[:subject]] }
                       .sort_by { |i| ISSUE_KINDS.index(i[:kind]) || 99 }
  end

  # Partial matches: shown as notes, never blocking (D-A)
  #
  # @return [Array<Hash>] { kind:, subject:, reason: }
  def notes
    @notes ||= results.select { |r| r["target_field"].present? && r["status"] == "partial_match" }.map do |r|
      { kind: "Partial Match", subject: field_label(r["target_field"]),
        reason: "only partly matches #{compared_documents(r)}" }
    end
  end

  # The documents the last run could not check (an LLM call failed for them)
  def unchecked_documents
    Array(verification["errors"])
  end

  # Required details still missing or invalid on the form (R4) — the KYC's own validation, run on a
  # fresh copy so this page's record is not touched. Plain code, no LLM: correct on every Save, at once.
  # A missing detail is named by its field ("Address"); any other problem keeps its full message.
  #
  # @return [Array<String>]
  def form_errors
    @form_errors ||= begin
      copy = InvestorKyc.find(kyc.id)
      if copy.valid?
        []
      else
        copy.errors.map { |error| error.type == :blank ? attribute_label(error.attribute) : error.full_message }.uniq
      end
    end
  end

  # Required details still blank, as saved (names only, no format checks — R5): listed for fund staff as still
  # missing, never a block — staff may send and verify an incomplete KYC (funds verify old KYCs as they stand).
  # A fresh copy, so this page's record is not touched.
  #
  # @return [Array<String>]
  def missing_details
    @missing_details ||= InvestorKyc.find(kyc.id).missing_required_details
  end

  # What the page lists as still missing — the same list that greys out the send button: for investors every problem
  # full validation finds (R4), for fund staff only blank required details (D-K)
  #
  # @param investor [Boolean] an investor-facing user (investor role or magic link)
  # @return [Array<String>]
  def missing_for(investor:)
    investor ? form_errors : missing_details
  end

  # May this user press Send To Fund / Mark as Submitted? Investors only with a valid form and no check under way
  # (R4); fund staff always (D-K): missing details are listed to them, never enforced.
  #
  # @param investor [Boolean] an investor-facing user (investor role or magic link)
  # @return [Boolean]
  def sendable?(investor:)
    return false if sent?
    # Staff are never blocked by missing details, nor by a check under way (the typed "confirm" covers it)
    return true unless investor

    form_errors.empty? && state != :running
  end

  # Why Send To Fund / Mark as Submitted is greyed out — the button's tooltip
  #
  # @return [String, nil]
  def not_sendable_reason(investor:)
    return nil if sendable?(investor:)
    return "This KYC has already been sent." if sent?
    return "Available when the document check finishes." if investor && state == :running

    count = investor ? form_errors.size : missing_details.size
    "Complete the form first — #{count} required #{'detail'.pluralize(count)} #{count == 1 ? 'is' : 'are'} missing."
  end

  # Does Send To Fund need the typed "confirm" on top of the checkbox? Whenever the documents are not
  # known to be clean: issues found, never checked, changed since, or the check could not finish (D-C).
  def acknowledgement_required?
    %i[issues pending running out_of_date could_not_run].include?(state)
  end

  # Every time this KYC was sent through Send To Fund / Mark as Submitted, newest first: the current send (if it
  # still stands), then the earlier ones that a Re-open or Request Updates ended
  #
  # @return [Array<Hash>] the stored confirmations ("at", "by", "as", "check_state", "issues")
  def sends
    [confirmation, *Array(verification["history"]).reverse].compact
  end

  # Which popup the saver's page opens when this run's result arrives (section 5.4), or nil for none.
  # Missing details and document issues both open "Issues found"; a clean, complete KYC opens Send To Fund.
  #
  # @return [Symbol, nil] :send_to_fund, :issues_found
  def auto_popup
    case state
    when :clean, :not_required then form_errors.any? ? :issues_found : :send_to_fund
    when :issues, :could_not_run then :issues_found
    end
  end

  # A version string for the status bar: the catch-up / poll code swaps the bar only when it changes,
  # so live progress text is not overwritten by an identical "running" bar every few seconds (R8)
  def version
    [state, run_id, verification["checked_at"], issues.size, form_errors.size, confirmation&.dig("at")].join("-")
  end

  # A field's label as the form shows it: the custom field's label, else the model's attribute name
  def field_label(field)
    return "" if field.blank?

    custom = kyc.form_type&.form_custom_fields&.find { |f| f.name == field }
    custom&.label.presence || attribute_label(field)
  end

  # A column's label: an all-capitals column (PAN, CIN) keeps its spelling — human_attribute_name gives "Pan"
  def attribute_label(attribute)
    InvestorKyc.detail_label(attribute)
  end

  private

  def compute_state
    return :not_active unless extractor_active?
    return sent_acknowledged? ? :sent_acknowledged : :sent if sent?
    return :not_required if rules.empty?

    case verification["state"]
    when "running"
      started = Time.zone.parse(verification["started_at"].to_s) if verification["started_at"].present?
      started.nil? || started < STUCK_AFTER.ago ? :could_not_run : :running
    when "could_not_run" then :could_not_run
    when "checked" then checked_state
    else :pending
    end
  end

  # Was the KYC sent with the typed "confirm"? Either issues were open, or the documents were not known to be clean
  # (check_state: never checked, changed since, or the check could not finish) — the fund must see both (D-C)
  def sent_acknowledged?
    return false if confirmation.blank?

    Array(confirmation["issues"]).any? || UNCHECKED_STATES.include?(confirmation["check_state"])
  end

  # A finished check: changed since → out of date; an LLM call failed → could not run; else the result
  def checked_state
    return :out_of_date if verification["fingerprint"] != current_fingerprint
    return :could_not_run if unchecked_documents.any?

    issues.any? ? :issues : :clean
  end

  # The fingerprint of the KYC as it is in the DB now, over the fields the check compared
  def current_fingerprint
    fields = Array(verification["fields"])
    copy = InvestorKyc.find(kyc.id)
    values = fields.index_with { |field| read_field(copy, field).to_s }
    self.class.fingerprint_of(values, self.class.document_ids(copy.documents))
  end

  # Reads a field the way the agent does: a DB column, else a custom field in json_fields
  def read_field(record, field)
    InvestorKyc.column_names.include?(field) ? record.public_send(field) : record.json_fields&.dig(field)
  end

  # The stored results — none when this KYC's form has no rules: results left from another form type or an
  # older configuration were not checked against this form, so they must not show as its issues
  def results
    return [] if rules.empty?

    Array(kyc.extraction_results).grep(Hash)
  end

  # The issues one stored result stands for
  def issues_in(result)
    found = []
    doc = result["primary_doc"].to_s

    # The file is not what its label says
    if result["document_valid"] == false
      found << { kind: "Invalid Doc", subject: doc,
                 reason: ["does not look like the #{doc}", result["validation_note"].presence].compact.join(" — ") }
    end

    # The KYC's value disagrees with a second document
    if result["target_field"].present? && result["status"] == "mismatch"
      found << { kind: "Mismatch", subject: field_label(result["target_field"]),
                 reason: "does not match #{compared_documents(result)}" }
    end

    # Older than allowed — re-done against today (R7); the stored status is the fallback for old results
    max_age = result["max_age_months"].to_i
    found << { kind: "Stale Doc", subject: doc, reason: "is older than #{max_age} #{'month'.pluralize(max_age)}" } if stale_today?(result, max_age)
    found
  end

  def stale_today?(result, max_age)
    date = Date.parse(result["document_date"].to_s) if result["document_date"].present?
    return date < Time.zone.today - max_age.months if date && max_age.positive?

    result["freshness_status"] == "stale"
  rescue Date::Error
    result["freshness_status"] == "stale"
  end

  # The documents a field was compared with, each once. Results saved before the extractor de-duplicated them read
  # "CML, CML" (two rules comparing the same field with the same document)
  def compared_documents(result)
    result["cross_verify_doc"].to_s.split(",").map(&:strip).compact_blank.uniq.join(", ")
  end
end
