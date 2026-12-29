# "Onboard Stakeholder": one wizard that creates the stakeholder, its login, a blank KYC, an
# optional commitment and advisor, and sends the KYC email — see InvestorOnboarding / InvestorOnboard.
class InvestorOnboardingsController < ApplicationController
  after_action :verify_authorized

  # GET /investor_onboardings/new(?fund_id=) — a fund id starts with the commitment step on
  # ?investment_opportunity_id= / deal_id= / secondary_sale_id= — an outside advisor's prospect, with an interest in place
  # of the commitment
  def new
    @onboarding = InvestorOnboarding.new(current_user:, **target_params)
    authorize_onboarding(@onboarding, :new?)
    # An outside advisor's own firm has no funds: they start from Onboard LPs, which names the fund, opportunity, deal or sale
    nothing_picked = @onboarding.fund_id.blank? && @onboarding.delegated_target.nil?
    return redirect_to(onboard_lps_path) if nothing_picked && !policy(@onboarding).staff_may_create?
    # Staff add an interest on the record's own page, never here
    kind = @onboarding.prospect_kind
    return redirect_to(kind.record_path(@onboarding.public_send(kind.id_attribute))) if kind && !@onboarding.delegated?

    @onboarding.category = @onboarding.investor_categories.first
    @onboarding.commitment_date = Time.zone.today
    if params[:fund_id].present?
      @onboarding.add_commitment = true
      # An outside advisor starts as the LP's advisor (D7); staff start with the step as it always was
      @onboarding.default_advisor_to_current_user if @onboarding.delegated?
    elsif @onboarding.for_interest?
      @onboarding.default_advisor_to_current_user
    end
    set_bread_crumbs
  end

  # POST /investor_onboardings
  def create
    @onboarding = InvestorOnboarding.new(onboarding_params.merge(current_user:))
    authorize_onboarding(@onboarding)
    result = InvestorOnboard.call(onboarding: @onboarding)

    if result.success?
      # What was not done although the onboarding succeeded (a document not generated) - amber, stays until dismissed
      flash[:warning] = result.warnings.map { |warning| "#{warning}." }.join(" ") if result.warnings.any?
      redirect_to after_onboarding_path(result), notice: success_message(result)
    else
      # A fund (or opportunity, deal, sale) the advisor may not onboard into, caught by the form's own check rather than the policy
      record_refusal(@onboarding) if (@onboarding.delegated? && @onboarding.errors[:fund_id].any?) ||
                                     OnboardingTarget::PROSPECT_KINDS.any? { |kind| @onboarding.errors[kind.id_attribute].any? }
      set_bread_crumbs
      render :new, status: :unprocessable_entity
    end
  end

  # GET /investor_onboardings/fund_fields?fund_id= (turbo-stream) — redraws the fund-dependent
  # fields: fund closes, unit types, folio ID, and the fund's ad-hoc KYC notifications
  def fund_fields
    @onboarding = InvestorOnboarding.new(current_user:, fund_id: params[:fund_id], add_commitment: true,
                                         commitment_date: Time.zone.today)
    authorize_onboarding(@onboarding)
    # Staff may only pick a fund they can edit; an outside advisor's fund was authorized above (Onboard)
    @onboarding.fund_id = nil if @onboarding.fund && !@onboarding.delegated? && !policy(@onboarding.fund).update?
    respond_to(&:turbo_stream)
  end

  # GET /investor_onboardings/advisor_lookup?email= (json) — names to prefill the advisor step.
  # Answers only for an advisor this company already works with (an advisor user on one of its
  # stakeholders, or an advisor of the company itself); any other email gets the
  # same empty answer as an unknown one, so this cannot be used to find out who has a login.
  def advisor_lookup
    authorize_onboarding(helper_onboarding)
    # Nothing is revealed about the fund company's advisors to an outside advisor
    return render(json: {}) if helper_onboarding.delegated?

    user = known_advisor_user(params[:email].to_s.strip)
    firm = user && (user.advisor_entity || user.entity)
    render json: user ? { first_name: user.first_name, last_name: user.last_name, entity_name: firm&.name, entity_id: firm&.id } : {}
  end

  # GET /investor_onboardings/stakeholder_check?investor_name=&primary_email= (json) - the Stakeholder
  # step's live duplicate check (investor_onboarding_controller.js): for each field given, nil when it is
  # free, else the problem. Names the existing stakeholder, with a link, only when this user may open it;
  # otherwise says only that the firm has one, so it can't be used to read stakeholders the user can't see.
  def stakeholder_check
    authorize_onboarding(helper_onboarding)
    render json: InvestorOnboarding::DUPLICATE_MESSAGES.keys.index_with { |attr| duplicate_problem(attr) if params.key?(attr) }.compact_blank
  end

  # POST /investor_onboardings/tax_id_check {pan:} (json) - the KYC step's live Tax ID check
  # (investor_onboarding_controller.js#checkTaxId). {} when no KYC in the firm has it, else a warning: not an
  # error, since the same tax id on two stakeholders can be right (InvestorOnboarding.existing_tax_id_kyc).
  # POST so the tax id is in the body, which the parameter filter (pan) hides, not in an access-logged URL.
  # Names and links the stakeholder only when this user may open that KYC, as #stakeholder_check does.
  def tax_id_check
    authorize_onboarding(helper_onboarding)
    # An outside advisor is not told which Tax IDs the fund company already holds
    return render(json: {}) if helper_onboarding.delegated?

    kyc = InvestorOnboarding.existing_tax_id_kyc(helper_onboarding.entity, params[:pan])
    return render(json: {}) unless kyc

    message = "#{InvestorOnboarding.tax_id_label} is already on the KYC of another stakeholder in your firm. You can still onboard, but check this isn't the same investor"
    return render(json: { message: }) if helper_onboarding.delegated? || !policy(kyc).show?

    render json: { message:, name: kyc.investor.investor_name, url: investor_kyc_path(kyc) }
  end

  private

  def duplicate_problem(attr)
    investor = InvestorOnboarding.existing_stakeholder(helper_onboarding.entity, attr, params[attr])
    return nil unless investor

    message = "#{InvestorOnboarding.human_attribute_name(attr)} #{InvestorOnboarding::DUPLICATE_MESSAGES[attr]}"
    # An outside advisor is told only that it exists: they cannot open the fund company's other records
    return { message: } if helper_onboarding.delegated? || !policy(investor).show?

    { message:, name: investor.investor_name, url: investor_path(investor) }
  end

  # InvestorOnboardingPolicy: fund staff as always, or an outside advisor holding Onboard on the fund in the record
  def authorize_onboarding(onboarding = InvestorOnboarding.new(current_user:), query = :create?)
    authorize(onboarding, query)
  rescue Pundit::NotAuthorizedError
    record_refusal(onboarding)
    raise
  end

  # An advisor refused here (Onboard removed, or a fund they never had) is a security event; fund staff refused for
  # lack of the stakeholder permission are not (design Security item 20). Never fails the request.
  def record_refusal(onboarding)
    return unless OnboardingAuthority.advisor?(current_user)

    # Only a refusal for a named record is worth logging, and it belongs in that company's log
    kind = OnboardingTarget::KINDS.find { |one| onboarding.public_send(one.id_attribute).present? }
    target = kind&.model&.find_by(id: onboarding.public_send(kind.id_attribute))
    return unless target

    SecurityEvents.record("onboard.refused", user: current_user, outcome: :failure, entity_id: target.entity_id,
                                             details: { kind.key => target.name })
  end

  # What the helper endpoints (live checks) work on: the company the wizard is onboarding into. The wizard's JS sends
  # fund_id (or the opportunity's, deal's or sale's id) when an outside advisor is onboarding, so the checks look in that company, not
  # the advisor's firm.
  def helper_onboarding
    @helper_onboarding ||= InvestorOnboarding.new(current_user:, **target_params)
  end

  # Which fund, opportunity, deal or sale the request names (OnboardingTarget)
  def target_params
    OnboardingTarget::ID_ATTRIBUTES.index_with { |attribute| params[attribute].presence }
  end

  # Fund staff land on the stakeholder as always. An outside advisor cannot open the fund company's stakeholder
  # page, so they land on the KYC they now advise (visible through the commitment, ⑦)
  def after_onboarding_path(result)
    return investor_path(result.investor) unless @onboarding.delegated?
    # Before a commitment an advisor cannot open a KYC's page, and they are not switched into the new client yet
    return onboard_lps_path(sent: OnboardLpsController.sent_token(result.prospect_interest, current_user)) if result.prospect_interest

    investor_kyc_path(result.investor_kyc)
  end

  # Only rows this company owns. Not an advisor grant on a stakeholder's investor entity: that LP
  # entity is shared by every fund company the LP invests with, so another company's advisor
  # would show up here. A folio advisor this company added always has a Stakeholder User row in
  # this company (AddFolioInvestorAdvisor → CreateInvestorAccessForInvestorAdvisor).
  def known_advisor_user(email)
    return nil if email.blank?

    entity = helper_onboarding.entity
    InvestorAccess.find_by(entity_id: entity.id, email:, is_investor_advisor: true)&.user ||
      InvestorAdvisor.find_by(entity_id: entity.id, email:)&.user
  end

  def success_message(result)
    created = ["Stakeholder", ("user" if result.investor_access), ("KYC" if result.investor_kyc), ("commitment" if result.capital_commitment),
               ("investor advisor" if result.investor_advisor), ("interest" if result.prospect_interest)].compact
    message = "#{created.to_sentence} created."
    message += " The KYC email is being sent." if @onboarding.send_notification
    # Generate document queued (the "Document generated" alert follows); why it was not is in flash[:warning]
    message += " #{result.capital_commitment.commitment_template_names.to_sentence} #{result.capital_commitment.commitment_template_names.size == 1 ? 'is' : 'are'} being generated." if @onboarding.generate_documents && result.capital_commitment && result.warnings.empty?
    message
  end

  def set_bread_crumbs
    @bread_crumbs = { Stakeholders: investors_path, 'Onboard Stakeholder': nil }
  end

  # Every attribute the form posts (InvestorOnboarding.form_attributes), so a field added to the model
  # is submittable without a second list to keep in step - and importable, via InvestorOnboardingColumns
  def onboarding_params
    params.require(:investor_onboarding).permit(*InvestorOnboarding.form_attributes)
  end
end
