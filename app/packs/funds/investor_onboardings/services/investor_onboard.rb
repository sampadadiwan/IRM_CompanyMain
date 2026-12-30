# Saves an InvestorOnboarding: stakeholder → login → blank KYC → commitment → advisor → interest, then the
# KYC email. (Commitment for a fund; interest, instead, for an advisor's prospect on an opportunity, deal or
# secondary sale, and there the KYC only if the firm asks for it: InvestorOnboarding#asks_for_kyc?.) Each record goes through the same model/operation the individual screens use, so the
# callbacks, access rights and folder setup behind them are unchanged.
#
# All or nothing: the records are created in one transaction, and anything that fails (a
# validation, a policy check, an operation's own error) rolls every one of them back and is
# reported on the form. The email is queued only after the commit, so it never points an LP at a
# KYC that was rolled back.
#
#   result = InvestorOnboard.call(onboarding:)
#   result = InvestorOnboard.call(onboarding:, import_upload:) # from ImportInvestorOnboarding
#   result.success? # => true / false (errors are on onboarding.errors)
#   result.investor, result.investor_kyc, ...
#
# A Tax ID already on another stakeholder's KYC is NOT refused (InvestorOnboarding.existing_tax_id_kyc):
# the wizard only warns about it while it is typed.
#
# With generate_documents, the commitment's template is generated after the commit too
# (#generate_commitment_document). Anything that stopped it is in result.warnings - the onboarding
# itself still succeeded.
class InvestorOnboard
  # prospect_interest: the ExpressionOfInterest, DealInvestor or (buyer's) Interest of an advisor's prospect
  # warnings: things that did not happen although the onboarding succeeded (e.g. a document not generated)
  # notes: what the uploader should know about an import row that did all it was asked (a stakeholder was reused)
  Result = Struct.new(:success, :investor, :investor_access, :investor_kyc, :capital_commitment, :investor_advisor, :prospect_interest, :warnings, :notes, keyword_init: true) do
    def success?
      success
    end
  end

  # import_upload: the upload whose row this is, or nil for the wizard. When given, every record
  # created is stamped with it (import_upload_id), which is how the upload lists and, on request,
  # deletes what it imported (ImportUpload::IMPORTED_DATA_MODELS), and the stakeholder is flagged
  # imported, as ImportInvestor does, so it does not send the "stakeholder added" email.
  def self.call(onboarding:, import_upload: nil)
    new(onboarding, import_upload).call
  end

  def initialize(onboarding, import_upload = nil)
    @import_upload = import_upload
    @onboarding = onboarding
    @user = onboarding.current_user
    @entity = onboarding.entity
    @warnings = []
    @notes = []
  end

  def call
    return result(false) unless onboarding.valid?
    # An outside advisor is asked again here, not only at the door: a caller that skipped the door still
    # cannot create anything without Onboard on the fund (X3, X6)
    return result(false) unless delegated_authority_held?

    created = false
    # requires_new: a savepoint, so the rollback still undoes everything when the caller is
    # already in a transaction (a plain nested block would swallow the Rollback and keep the rows).
    # DeferJobsToCommit: the operations queue jobs as they go (bank/PAN checks, remittances, the KYC
    # workflow's notification); held until COMMIT so Sidekiq can't run one against rows not yet
    # committed - a Noticed notification that does is discarded, not retried - and dropped on rollback.
    DeferJobsToCommit.during do
      ActiveRecord::Base.transaction(requires_new: true) do
        created = create_investor && create_user && create_kyc && create_commitment && create_advisor && create_interest
        raise ActiveRecord::Rollback unless created
      end
    end
    return result(false) unless created

    send_notification
    announce_prospect if @prospect_interest
    generate_commitment_document
    result(true)
  end

  private

  attr_reader :onboarding, :user, :entity, :import_upload

  # Attributes that mark a record as made by the upload; empty for the wizard
  def import_attrs
    import_upload ? { import_upload_id: import_upload.id } : {}
  end

  def create_investor
    @investor = onboarding.reused_stakeholder
    return reuse_investor if @investor

    @investor = Investor.new(entity:, investor_name: onboarding.investor_name, primary_email: onboarding.primary_email,
                             category: onboarding.category, tag_list: onboarding.tag_list, **import_attrs,
                             imported: import_upload.present?)
    return denied("add stakeholders") unless allowed?(@investor, :create?)

    save_record(@investor, "Stakeholder") && company_allowed?
  end

  # The form has checked this already (InvestorOnboarding#company_can_be_onboarded_by_an_advisor). Asked again of the company the
  # stakeholder is now linked to, which another request may have made or changed since; false undoes everything
  def company_allowed?
    return true if !onboarding.guards_company? || InvestorOnboarding.advisor_may_onboard_company?(@investor.investor_entity)

    onboarding.errors.add(:primary_email, InvestorOnboarding::COMPANY_REFUSED)
    false
  end

  # A sheet row for a stakeholder the company already has: its name, category and tags are left as they are, and it is
  # not stamped with the upload, so Delete Imported Data on this upload does not remove it. Always noted on the row, so
  # the uploader sees which rows did not create a stakeholder.
  def reuse_investor
    return denied("add to the stakeholder #{@investor.investor_name}") unless allowed?(@investor, :update?)

    @notes << "Added to the existing stakeholder #{@investor.investor_name}: a new KYC#{' and commitment' if onboarding.add_commitment}"
    true
  end

  # The reused stakeholder's user of that email: kept as is, apart from topics the row gives (as for an advisor)
  def reuse_user(access)
    @investor_access = access
    return denied("add users to this stakeholder") unless allowed?(access, :update?)

    @notes << "#{access.email} is already a user of the stakeholder but is not approved, and was left so" unless access.approved
    return true if onboarding.notification_topics.blank?

    access.tag_list = InvestorAccess.parse_notification_topics(onboarding.notification_topics)
    save_record(access, "User")
  end

  def create_user
    return true unless onboarding.add_user

    # Only a reused stakeholder can have one already
    existing = @investor.investor_accesses.find_by(email: onboarding.access_email)
    return reuse_user(existing) if existing

    @investor_access = InvestorAccess.new(investor: @investor, entity_id: @investor.entity_id, email: onboarding.access_email,
                                          first_name: onboarding.first_name, last_name: onboarding.last_name,
                                          phone: onboarding.phone.presence, approved: true, email_enabled: true, granted_by: user.id,
                                          # Canonical spelling ("kyc" -> "KYC"); known topics only (InvestorOnboarding validates)
                                          tag_list: InvestorAccess.parse_notification_topics(onboarding.notification_topics), **import_attrs)
    @investor_access.call_code = onboarding.call_code if onboarding.call_code.present?
    # Same rule as the "Add user" screen (InvestorAccessesController#create): an advisor's login
    # is added through the advisor step, not as the stakeholder's own user
    @investor_access.disallow_investor_advisor = true
    return denied("add users to this stakeholder") unless allowed?(@investor_access, :create?)

    save_user
  end

  # The login's own messages name the company an existing login belongs to, or say it is another advisor's. An outside
  # advisor is told neither, only that the email can't be used
  def save_user
    return save_record(@investor_access, "User") unless onboarding.guards_company?
    return true if @investor_access.save

    known = %i[user email].select { |attribute| @investor_access.errors.delete(attribute) }
    messages = @investor_access.errors.full_messages
    messages << "#{@investor_access.email} can't be given access to this stakeholder" if known.any?
    copy_errors(messages, "User")
  end

  # The KYC form for a row / wizard with no form chosen (H-FT3): the only form of the row's KYC class,
  # else the one tagged Default - the same rule as the KYC and commitment imports (FormType.for_blank_tag).
  # It used to be the LATEST form, so an entity with Default + Gift silently gave every such LP Gift.
  # With several forms and none Default there is nothing better to go on, so the latest is kept.
  def blank_tag_form_type_id
    form_types = entity.form_types.where(name: onboarding.kyc_class_name).order(:id).to_a
    (FormType.for_blank_tag(form_types) || form_types.last)&.id
  end

  def create_kyc
    # The opportunity, deal or sale has "Ask for KYC" off: no KYC, and any KYC details posted are ignored
    return true unless onboarding.asks_for_kyc?

    # A form set on the fund, opportunity, deal or sale wins over the one picked
    required = onboarding.required_kyc_form
    note_kyc_form_changed(required) if required && onboarding.form_type_id && onboarding.form_type_id != required.id
    form_type_id = required&.id || onboarding.form_type_id || blank_tag_form_type_id
    # PAN: the Tax ID, when given - the LP sees it already filled in on the KYC form. With PAN
    # verification on, InvestorKycCreate's validate_pan_card queues VerifyPanJob for it (held until
    # COMMIT, see #call), as it does when a fund user types a PAN on the KYC screen.
    @investor_kyc = InvestorKyc.new(entity:, investor: @investor, kyc_type: onboarding.kyc_type, form_type_id:,
                                    full_name: onboarding.investor_name, esign_emails: onboarding.esign_emails,
                                    InvestorKyc.tax_identifier_column => onboarding.pan, import_ref_id: onboarding.import_ref_id, **import_attrs)
    @investor_kyc.bank_change_actor = user
    @investor_kyc.bank_change_source = "screen"
    return denied("create KYCs") unless allowed?(@investor_kyc, :create?)

    # A fund user's save skips the KYC's own validations (the LP fills it in later), so this is a blank form
    run_operation(InvestorKycCreate.call(investor_kyc: @investor_kyc, investor_user: false, user_id: user.id), @investor_kyc, "KYC")
  end

  # A sheet row that named another form is told which one was used
  def note_kyc_form_changed(required)
    @notes << "The KYC is on the form \"#{required.tag.presence || 'Default'}\", the only one #{(onboarding.delegated_target || onboarding.fund).name} takes"
  end

  def create_commitment
    return true unless onboarding.add_commitment

    fund = onboarding.fund
    return denied("add commitments to #{fund.name}") unless allowed?(fund, :update?)

    @capital_commitment = CapitalCommitment.new(entity_id: fund.entity_id, fund:, investor: @investor, investor_kyc: @investor_kyc,
                                                commitment_date: onboarding.commitment_date, fund_close: onboarding.fund_close,
                                                unit_type: onboarding.unit_type.presence, folio_id: onboarding.folio_id,
                                                folio_currency: fund.currency, orig_folio_committed_amount: onboarding.orig_folio_committed_amount,
                                                esign_emails: onboarding.esign_emails, **import_attrs)
    # Generating commitment documents then makes only this template for it (CapitalCommitmentDocJob)
    templates = onboarding.commitment_template_documents
    @capital_commitment.commitment_template_name = templates.map(&:name).join(",") if templates.any?
    return denied("add commitments") unless allowed?(@capital_commitment, :create?)

    run_operation(CapitalCommitmentCreate.call(capital_commitment: @capital_commitment), @capital_commitment, "Commitment")
  end

  def create_advisor
    return true unless onboarding.add_advisor

    # The commitment's fund, or what the interest is in
    fund = onboarding.advisor_target
    # Same check as InvestorAdvisorsController#create_for_investor (company admin, investor and fund ours)
    # An outside advisor is added by the Onboard check (delegated_allowed?), not by the company-admin rule
    allowed = delegated? || InvestorAdvisorPolicy.new(user, { investor_advisor: InvestorAdvisor.new, investor: @investor, fund: }).create_for_investor?
    return denied("add investor advisors") unless allowed

    return add_several_advisors(fund) if onboarding.several_advisors?

    # A firm picked from the company's own goes by id; "Other" passes only a name, which
    # AddFolioInvestorAdvisor matches among the platform's advisory firms or creates as a new one
    firm = onboarding.advisor_firm
    add_folio_advisor(fund, onboarding.advisor_email, "Investor advisor",
                      advisor_entity_id: firm&.id, advisor_entity_name: firm ? firm.name : onboarding.advisor_entity_name,
                      first_name: onboarding.advisor_first_name, last_name: onboarding.advisor_last_name)
  end

  # Import only. All of them have logins (InvestorOnboarding#several_advisors_are_advisors), so no user or firm is
  # created: with no name or firm passed, one could not be even if a login vanished in between.
  # map, then all?: every advisor is tried so every failure is reported; a single one still undoes the whole row.
  def add_several_advisors(fund)
    onboarding.several_advisor_emails.map { |email| add_folio_advisor(fund, email, "Investor advisor #{email}") }.all?
  end

  # label: how an error names this advisor. firm_and_name: only used by AddFolioInvestorAdvisor for a new login
  def add_folio_advisor(fund, email, label, **firm_and_name)
    @investor_advisor = InvestorAdvisor.build_for_folio(investor: @investor, fund:, email:, acting_user: user)
    @investor_advisor.import_upload_id = import_upload&.id
    # In a sale the advisor acts for a buyer, and only a buyer
    sale_side = fund.is_a?(SecondarySale) ? "Buyer" : nil
    result = AddFolioInvestorAdvisor.call(investor_advisor: @investor_advisor, investor: @investor, fund:, sale_side:, params: { investor_advisor: firm_and_name })
    @investor_advisor = result[:investor_advisor] || @investor_advisor
    run_operation(result, @investor_advisor, label) && apply_advisor_notification_topics(result[:investor_access])
  end

  # The advisor's Notification Topics go on the access AddFolioInvestorAdvisor gave them to this stakeholder:
  # that access is what Investor#notification_users reads, the same as for the stakeholder's own user.
  def apply_advisor_notification_topics(investor_access)
    return true if onboarding.advisor_notification_topics.blank? || investor_access.nil?

    investor_access.tag_list = InvestorAccess.parse_notification_topics(onboarding.advisor_notification_topics)
    save_record(investor_access, "Advisor user")
  end

  # An advisor's prospect: an interest in the prospect's own name for the firm to decide on, made by the operation the
  # firm's own screens use
  def create_interest
    return true unless onboarding.for_interest?

    # Read again: it may have been closed, or turned into an SPV, since the form was checked
    kind = onboarding.prospect_kind
    target = kind.model.find(onboarding.public_send(kind.id_attribute))
    return copy_errors(["#{target.name} no longer takes interests"], "Interest") unless OnboardingTarget.open?(target)

    operation, name, @prospect_interest = build_interest(target)
    return denied("send an interest") unless allowed?(@prospect_interest, :create?)

    # The limits (ticket sizes, a sale's price range) are the record's own checks
    run_operation(operation.call(name => @prospect_interest), @prospect_interest, "Interest") && grant_investor_access(target)
  end

  # The investor sees the deal or sale they were brought into. An opportunity does this itself
  # (ExpressionOfInterest#give_access_rights)
  def grant_investor_access(target)
    return true if target.is_a?(InvestmentOpportunity)

    right = AccessRight.new(owner: target, entity:, investor: @investor, access_type: target.class.name,
                            metadata: target.is_a?(SecondarySale) ? "Buyer" : "Investor", granted_by: user, notify: false)
    save_record(right, "Access")
  end

  # [the operation, what it calls the record, the record]
  def build_interest(target)
    case target
    when InvestmentOpportunity then [EoiCreate, :expression_of_interest, build_expression_of_interest(target)]
    when Deal then [DealInvestorCreate, :deal_investor, build_deal_investor(target)]
    when SecondarySale then [InterestCreate, :interest, build_buyer_interest(target)]
    end
  end

  # Unapproved, so approving it, allocating it and turning it into an SPV commitment are the ordinary steps. Never a typed
  # client name (investor_name): that is what the relationship managers' flow used, and it would make approval create a
  # second stakeholder (EoiApprove).
  def build_expression_of_interest(opportunity)
    ExpressionOfInterest.new(entity:, user:, investor: @investor, eoi_entity_id: @investor.investor_entity_id,
                             investment_opportunity: opportunity, investor_kyc: @investor_kyc, amount: onboarding.interest_amount)
  end

  # Waiting for the firm (Deal#waiting_status).
  # created_by_user_id is left out on purpose: the deal's step tasks would be given to the advisor.
  def build_deal_investor(deal)
    DealInvestor.new(entity:, deal:, investor: @investor, investor_kyc: @investor_kyc, status: deal.waiting_status, primary_amount: onboarding.interest_amount,
                     source: "Onboarded by #{user.full_name}".truncate(255))
  end

  # A buyer's interest, not short-listed: it counts for nothing in the sale until the firm short-lists it
  def build_buyer_interest(secondary_sale)
    Interest.new(entity:, user:, investor: @investor, interest_entity_id: @investor.investor_entity_id, secondary_sale:, investor_kyc: @investor_kyc,
                 quantity: onboarding.interest_quantity, price: onboarding.interest_price)
  end

  # After commit only. The KYC was saved with send_kyc_form_to_user off so InvestorKycCreate did
  # not queue SendKycFormJob inside the transaction; it is switched on here, as the "Send KYC to
  # Stakeholder" button does, and the job clears it again once sent.
  def send_notification
    if onboarding.notify_kyc_required?
      @investor_kyc.update_column(:send_kyc_form_to_user, true)
      SendKycFormJob.perform_later(@investor_kyc.id, custom_notification_id: onboarding.kyc_required_notification_id)
    elsif onboarding.notify_adhoc?
      onboarding.fund.adhoc_notification(onboarding.custom_notification_id, investor_kyc_ids: [@investor_kyc.id], triggered_by_user_id: user.id)
    end
  end

  # The firm's staff hear of an advisor's prospect. An opportunity's goes out as any investor's new interest does, so it is
  # announced once; a deal's or a sale's has its own notice. A commitment in a fund tells nobody.
  def announce_prospect
    case @prospect_interest
    when ExpressionOfInterest then NewInterestNotifier.announce(@prospect_interest, submitted_by: user)
    else AdvisorProspectNotifier.announce(@prospect_interest, advisor: user)
    end
  rescue StandardError => e
    # Everything is saved by now: a notice that fails must not show the advisor an error, or they would send it again
    Rails.logger.error("InvestorOnboard: staff not told of #{@prospect_interest.class.name} #{@prospect_interest.id}: #{e.class}: #{e.message}")
    ExceptionNotifier.notify_exception(e, data: { prospect_interest: @prospect_interest.to_global_id.to_s })
  end

  # After commit only, like the KYC email: the job loads the commitment and its KYC from the database.
  # The same job and arguments as "Generate <template name>" on the commitment page, so the fund's own
  # Commitment Template rules (CapitalCommitmentDocJob#resolve_templates) and the template's document
  # name pattern apply, and the uploader / wizard user gets the usual "Document generated" alert.
  def generate_commitment_document
    # Only when asked for and a commitment was made (generate_documents is ignored without one)
    return unless onboarding.generate_documents && @capital_commitment

    # Validated before saving, so the fund has them; none only if they were deleted in the meantime
    templates = onboarding.commitment_template_documents
    return @warnings << "#{onboarding.commitment_template} was not generated: the fund no longer has that template" if templates.empty?

    # One job per template, so each succeeds or is refused on its own (a PPM can be made while the consent is not)
    templates.each { |template| queue_commitment_document(template) }
  end

  def queue_commitment_document(template)
    # The new KYC is blank and never verified yet, so a template that generates only for verified KYCs
    # (Document#require_kyc_verified, on by default) would only be refused by the job. Say why here
    # instead of queuing a job that is bound to fail.
    unless template.allows_generation_for?(@investor_kyc)
      return @warnings << "#{template.name} was not generated for #{@capital_commitment}: the template generates only for verified KYCs. " \
                          "Generate it once the KYC is verified, or switch off Generate only when KYC is verified on the template"
    end

    # The same rule as the commitment page's Generate (CapitalCommitmentPolicy#generate_documentation?). Today
    # onboarding a commitment already needs update access on the fund, which implies it; asking the policy
    # keeps the two from drifting apart if either rule changes.
    return @warnings << "#{template.name} was not generated for #{@capital_commitment}: you are not allowed to generate its documents" unless allowed?(@capital_commitment, :generate_documentation?)

    CapitalCommitmentDocJob.perform_later(@capital_commitment.fund_id, @capital_commitment.id, user.id, template_id: template.id)
  end

  def allowed?(record, query)
    return delegated_allowed?(record, query) if delegated?

    Pundit.policy!(user, record).public_send(query)
  end

  # An outside advisor (OnboardingAuthority), not fund staff. The staff policies (company admin, employee with
  # fund update) cannot be met by an advisor and are not loosened for them: the Onboard check, made on the fund
  # in #delegated_authority_held?, stands in for them, and only for the records this engine creates in the fund's
  # own company. Generating documents is staff work, so it stays refused. D6 — design.md#d6--delegated-mode-in-the-engine
  def delegated_allowed?(record, query)
    return false if query == :generate_documentation?

    record.respond_to?(:entity_id) && record.entity_id == entity.id
  end

  def delegated?
    onboarding.delegated?
  end

  # Staff: nothing to ask. Outside advisor: Onboard on the fund, opportunity, deal or sale being onboarded into, read live
  def delegated_authority_held?
    return true unless delegated?
    return true if OnboardingAuthority.allowed?(user, onboarding.advisor_target)

    denied("onboard into this #{onboarding.prospect_kind&.noun || 'fund'}")
  end

  def denied(action)
    onboarding.errors.add(:base, "You are not allowed to #{action}")
    false
  end

  def save_record(record, label)
    return true if record.save

    copy_errors(record.errors.full_messages, label)
  end

  # Trailblazer results: errors are either on the record or in result[:errors]
  def run_operation(result, record, label)
    return true if result.success?

    messages = record.errors.full_messages.presence || Array(result[:errors]).flatten.compact_blank
    copy_errors(messages.presence || ["could not be saved"], label)
  end

  def copy_errors(messages, label)
    messages.each { |message| onboarding.errors.add(:base, "#{label}: #{message}") }
    false
  end

  def result(success)
    Result.new(success:, investor: @investor, investor_access: @investor_access, investor_kyc: @investor_kyc,
               capital_commitment: @capital_commitment, investor_advisor: @investor_advisor,
               prospect_interest: @prospect_interest, warnings: @warnings, notes: @notes)
  end
end
