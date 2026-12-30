# Whether each member of a US SPV may be sent documents to sign, and why not (us-spv-investor-onboarding, design
# card ③). Computed on every read, never stored, so an expiry or a new AML result counts at once. The members tab, the
# document page, the document policy and the e-sign job all ask here; none repeats a rule.
#
#   SpvEligibility.for(commitments)[commitment.id].status  # => :eligible, :needs_review or :blocked
#   SpvEligibility.esign_refusal(document)                 # => nil, or the sentence saying why not
class SpvEligibility
  # answer_reasons: the reasons about the investor's own answers, which the investor may read; the others (an AML match)
  # are the fund's. statements_due: required checkboxes not ticked. statements_open: every checkbox still to answer
  Result = Struct.new(:status, :reasons, :warnings, :declaration, :tax_form, :answer_reasons, :statements_due, :statements_open,
                      :valid_until, keyword_init: true) do
    def eligible? = status == :eligible

    # Only a new declaration puts it right
    def declaration_due? = answer_reasons.present?
  end

  CHECK_FAILED = "Cannot send for e-signature: the member's eligibility could not be checked. Try again, or contact support.".freeze

  CALL_CHECK_FAILED = "The member's eligibility for this SPV could not be checked. Try again, or contact support".freeze

  class << self
    # The firm's SPV switch turns declarations, tax forms and the checks on, on every site (user, 30 Dec 2026). Every
    # screen and check asks here, so a gate is never closed where the screens that open it are missing (E16)
    # The table is asked for because the code can be live before the migration is
    def enabled_for?(entity)
      entity.present? && entity.permissions.enable_spv? && InvestorEligibilityDeclaration.table_exists?
    end

    # Only a US SPV: the questions are US securities law. The cheap test first: every call and payment asks this
    def applies_to?(fund)
      fund.present? && fund.us_spv? && enabled_for?(fund.entity)
    end

    # Whether a KYC page has the "Eligibility and tax" card: only where the KYC's firm runs a US SPV (E27)
    def card?(investor_kyc)
      enabled_for?(investor_kyc.entity) && SpvFilingAccess.us_spvs.exists?(entity_id: investor_kyc.entity_id)
    end

    # @param commitments [ActiveRecord::Relation, Array<CapitalCommitment>] members of one or more US SPVs
    # @return [Hash{Integer => Result}] by commitment id, in a fixed number of queries
    def for(commitments)
      new(commitments.to_a).results
    end

    # H9, X6–X8 — nil when the document may go out. Only a commitment's own documents are gated
    def esign_refusal(document)
      return nil unless document.owner_type == "CapitalCommitment"

      commitment = document.owner
      return nil unless applies_to?(commitment&.fund)

      result = self.for([commitment])[commitment.id]
      return nil if result.eligible?

      "Cannot send for e-signature: #{member_name(commitment)} — #{result.reasons.join('; ')}"
    rescue StandardError => e
      # Fail closed: an unchecked member is not sent anything to sign
      ErrorReport.notify(e, source: "SpvEligibility", entity_id: document.entity_id)
      CHECK_FAILED
    end

    # H17, X9 — nil when this member may be sent calls and pay them, else the sentence saying why not. Only Blocked
    # members are held back; "Needs review" is the fund's own work and does not stop the money
    def call_refusal(commitment)
      return nil unless applies_to?(commitment&.fund)

      result = self.for([commitment])[commitment.id]
      return nil unless result.status == :blocked

      "#{member_name(commitment)} is Blocked for this SPV — #{result.reasons.join('; ')}"
    rescue StandardError => e
      # Fail closed, as for signatures
      ErrorReport.notify(e, source: "SpvEligibility", entity_id: commitment.entity_id)
      CALL_CHECK_FAILED
    end

    # The same for a whole fund, in a fixed number of queries; none at all for anything but a US SPV
    def blocked_commitment_ids(fund)
      return [] unless applies_to?(fund)

      self.for(fund.capital_commitments).filter_map { |id, result| id if result.status == :blocked }
    end

    def allows_esign?(document)
      esign_refusal(document).nil?
    end

    def member_name(commitment)
      commitment.investor_kyc&.full_name.presence || commitment.investor_name
    end
  end

  def initialize(commitments)
    @commitments = commitments
    # One query each, whatever the member count
    ActiveRecord::Associations::Preloader.new(records: commitments, associations: [:investor_kyc, { fund: :spv_setting }, :entity]).call
    kyc_ids = commitments.filter_map(&:investor_kyc_id).uniq
    @declarations = InvestorEligibilityDeclaration.where(investor_kyc_id: kyc_ids).order(:id).group_by(&:investor_kyc_id)
    @tax_forms = InvestorTaxForm.where(investor_kyc_id: kyc_ids).order(:id).index_by(&:investor_kyc_id) # the last one wins
    @screened_as_person = companies_screened_as_person
    @rules = commitments.map(&:fund).uniq(&:id).to_h { |fund| [fund.id, SpvDeclarationRule.new(fund)] }
    @answers = statement_answers(kyc_ids)
  end

  def results
    @commitments.to_h { |commitment| [commitment.id, result_for(commitment)] }
  end

  private

  def result_for(commitment)
    kyc = commitment.investor_kyc
    return Result.new(status: :blocked, reasons: ["No KYC on this commitment"], warnings: [], statements_due: [], statements_open: []) if kyc.nil?

    rule = @rules.fetch(commitment.fund_id)
    # Only the declarations given on this SPV's own words count (H21, E30, E37)
    declarations, others = @declarations.fetch(kyc.id, []).partition { |declaration| rule.covers?(declaration) }
    declaration = governing(declarations)
    answers, review = declaration ? declaration_reasons(declaration, rule) : [[missing_reason(others, rule)], []]
    add_events_told_elsewhere(declaration, others, answers, review)
    open = SpvAcknowledgement.open(rule.wording.checkboxes, @answers.fetch([commitment.fund_id, kyc.id], []))
    due = open.select { |box| box["required"] }
    # H19, X13 — a required checkbox not ticked holds signing and calls like any other block
    blocked = answers + (due.any? ? ["#{due.size} required #{'statement'.pluralize(due.size)} not ticked yet"] : [])
    review += aml_reasons(kyc)
    status = if blocked.any? then :blocked
             else
               review.any? ? :needs_review : :eligible
             end
    # What closes the gate comes first
    Result.new(status:, reasons: blocked + review, declaration:, tax_form: @tax_forms[kyc.id],
               warnings: warnings_for(commitment, declarations, declaration), answer_reasons: answers, statements_due: due, statements_open: open,
               valid_until: (rule.expires_on(declaration) if declaration&.accepted?))
  end

  # The checkbox answers of these investing entities, by [fund, KYC]. No query where no SPV has a checkbox
  def statement_answers(kyc_ids)
    funds = @rules.values.select { |rule| rule.wording.checkboxes.any? }.map { |rule| rule.fund.id }
    return {} if funds.empty?

    SpvAcknowledgement.where(fund_id: funds, investor_kyc_id: kyc_ids).to_a.group_by { |row| [row.fund_id, row.investor_kyc_id] }
  end

  # Why none of the declarations on file counts here
  def missing_reason(others, rule)
    return "No eligibility declaration yet" if others.empty?
    return "This SPV needs its own declaration" if others.any? { |declaration| rule.same_wording?(declaration) }

    "This SPV's declaration has its own wording: a new one is needed"
  end

  # E33 — a conviction or ban told to the firm in a newer declaration, on another SPV's words, is a fact about the investor
  # and not about the words. Until the fund has looked at it, or for good once accepted, it counts here too
  def add_events_told_elsewhere(declaration, others, answers, review)
    return if declaration.nil?

    told = others.select { |other| other.id > declaration.id && other.disqualifying_event && !other.rejected? }
    answers << "Disclosed a disqualifying event on another declaration" if told.any?(&:accepted?)
    review << "A disqualifying event on another declaration is waiting for review" if told.any?(&:pending_review?)
  end

  # Which declaration counts: one still to review that discloses an event (E14), else the newest reviewed one (E6),
  # else the newest still to review
  def governing(declarations)
    pending, reviewed = declarations.partition(&:pending_review?)
    pending.rfind(&:disqualifying_event) || reviewed.last || pending.last
  end

  # [reasons that block, reasons that need the fund's review]
  def declaration_reasons(declaration, rule)
    return [[], ["Declaration waiting for review"]] if declaration.pending_review?
    return [["Declaration rejected: #{declaration.review_note}"], []] if declaration.rejected?
    return [["Eligibility evidence expired on #{I18n.l(rule.expires_on(declaration))}"], []] if rule.expired?(declaration)

    blocked = []
    blocked << "Does not qualify as an accredited investor" if declaration.accredited_basis == InvestorEligibilityDeclaration::NONE
    blocked << "This SPV needs a qualified purchaser" if qualified_purchasers_only?(rule.fund) && [nil, "", "none"].include?(declaration.qp_basis)
    blocked << "Disclosed a disqualifying event" if declaration.disqualifying_event
    [blocked, []]
  end

  def qualified_purchasers_only?(fund)
    fund.spv_setting&.ic_exemption == "3c7"
  end

  # E8, E15, H11 — a person recording "No Match" with a reason clears both
  def aml_reasons(kyc)
    return [] if kyc.aml_manual_override? && kyc.aml_status == "no_match"

    reasons = []
    reasons << "Possible AML match not cleared" if kyc.aml_status == "potential_match"
    reasons << "Company screened as a person: screen it and record the result" if @screened_as_person.include?(kyc.id)
    reasons
  end

  def warnings_for(commitment, declarations, declaration)
    kyc = commitment.investor_kyc
    tax_form = @tax_forms[kyc.id]
    warnings = []
    # A newer submission does not undo a decision, but the fund should know it is there
    warnings << "A newer declaration is waiting for review" if !declaration&.pending_review? && declarations.last&.pending_review?
    warnings << "No tax form" if tax_form.nil?
    warnings << "#{tax_form.kind_label} expired on #{I18n.l(tax_form.expires_on)}" if tax_form&.expired?
    warnings << "Not screened for AML" if kyc.aml_status.blank?
    warnings << "Borrowed to invest" if declaration&.borrowed_to_invest
    warnings << "No country of residence" if kyc.country_code.blank?
    warnings << "No state" if kyc.country_code == ResidencyCodes::UNITED_STATES && kyc.us_state_code.blank?
    warnings
  end

  # Company KYCs whose newest report about the company itself was asked for as a person
  def companies_screened_as_person
    companies = @commitments.filter_map(&:investor_kyc).uniq.select(&:non_individual?).map(&:id)
    return Set.new if companies.empty?

    newest = AmlReport.where(investor_kyc_id: companies, custom_name: [nil, ""]).group(:investor_kyc_id).maximum(:id).values
    # response_data, which holds the whole answer, is left in the database
    AmlReport.where(id: newest).select(:id, :investor_kyc_id, :request_data)
             .select { |report| AmlEntityType.requested(report) == AmlEntityType::PERSON }.to_set(&:investor_kyc_id)
  end
end
