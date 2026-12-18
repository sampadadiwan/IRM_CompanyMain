# "Onboard Stakeholder": one wizard that creates the stakeholder, its login, a blank KYC, an
# optional commitment and advisor, and sends the KYC email — see InvestorOnboarding / InvestorOnboard.
class InvestorOnboardingsController < ApplicationController
  after_action :verify_authorized

  # GET /investor_onboardings/new(?fund_id=) — a fund id starts with the commitment step on
  def new
    authorize_onboarding
    @onboarding = InvestorOnboarding.new(current_user:)
    @onboarding.category = @onboarding.investor_categories.first
    @onboarding.commitment_date = Time.zone.today
    if params[:fund_id].present?
      @onboarding.add_commitment = true
      @onboarding.fund_id = params[:fund_id]
    end
    set_bread_crumbs
  end

  # POST /investor_onboardings
  def create
    authorize_onboarding
    @onboarding = InvestorOnboarding.new(onboarding_params.merge(current_user:))
    result = InvestorOnboard.call(onboarding: @onboarding)

    if result.success?
      # What was not done although the onboarding succeeded (a document not generated) - amber, stays until dismissed
      flash[:warning] = result.warnings.map { |warning| "#{warning}." }.join(" ") if result.warnings.any?
      redirect_to investor_path(result.investor), notice: success_message(result)
    else
      set_bread_crumbs
      render :new, status: :unprocessable_entity
    end
  end

  # GET /investor_onboardings/fund_fields?fund_id= (turbo-stream) — redraws the fund-dependent
  # fields: fund closes, unit types, folio ID, and the fund's ad-hoc KYC notifications
  def fund_fields
    authorize_onboarding
    @onboarding = InvestorOnboarding.new(current_user:, fund_id: params[:fund_id], add_commitment: true,
                                         commitment_date: Time.zone.today)
    @onboarding.fund_id = nil if @onboarding.fund && !policy(@onboarding.fund).update?
    respond_to(&:turbo_stream)
  end

  # GET /investor_onboardings/advisor_lookup?email= (json) — names to prefill the advisor step.
  # Answers only for an advisor this company already works with (an advisor user on one of its
  # stakeholders, or an advisor of the company itself); any other email gets the
  # same empty answer as an unknown one, so this cannot be used to find out who has a login.
  def advisor_lookup
    authorize_onboarding
    user = known_advisor_user(params[:email].to_s.strip)
    firm = user && (user.advisor_entity || user.entity)
    render json: user ? { first_name: user.first_name, last_name: user.last_name, entity_name: firm&.name, entity_id: firm&.id } : {}
  end

  # GET /investor_onboardings/stakeholder_check?investor_name=&primary_email= (json) - the Stakeholder
  # step's live duplicate check (investor_onboarding_controller.js): for each field given, nil when it is
  # free, else the problem. Names the existing stakeholder, with a link, only when this user may open it;
  # otherwise says only that the firm has one, so it can't be used to read stakeholders the user can't see.
  def stakeholder_check
    authorize_onboarding
    render json: InvestorOnboarding::DUPLICATE_MESSAGES.keys.index_with { |attr| duplicate_problem(attr) if params.key?(attr) }.compact_blank
  end

  # POST /investor_onboardings/tax_id_check {pan:} (json) - the KYC step's live Tax ID check
  # (investor_onboarding_controller.js#checkTaxId). {} when no KYC in the firm has it, else a warning: not an
  # error, since the same tax id on two stakeholders can be right (InvestorOnboarding.existing_tax_id_kyc).
  # POST so the tax id is in the body, which the parameter filter (pan) hides, not in an access-logged URL.
  # Names and links the stakeholder only when this user may open that KYC, as #stakeholder_check does.
  def tax_id_check
    authorize_onboarding
    kyc = InvestorOnboarding.existing_tax_id_kyc(current_user.entity, params[:pan])
    return render(json: {}) unless kyc

    message = "#{InvestorOnboarding.tax_id_label} is already on the KYC of another stakeholder in your firm. You can still onboard, but check this isn't the same investor"
    return render(json: { message: }) unless policy(kyc).show?

    render json: { message:, name: kyc.investor.investor_name, url: investor_kyc_path(kyc) }
  end

  private

  def duplicate_problem(attr)
    investor = InvestorOnboarding.existing_stakeholder(current_user.entity, attr, params[attr])
    return nil unless investor

    message = "#{InvestorOnboarding.human_attribute_name(attr)} #{InvestorOnboarding::DUPLICATE_MESSAGES[attr]}"
    return { message: } unless policy(investor).show?

    { message:, name: investor.investor_name, url: investor_path(investor) }
  end

  def authorize_onboarding
    authorize(Investor.new(entity_id: current_user.entity_id), :create?)
  end

  # Only rows this company owns. Not an advisor grant on a stakeholder's investor entity: that LP
  # entity is shared by every fund company the LP invests with, so another company's advisor
  # would show up here. A folio advisor this company added always has a Stakeholder User row in
  # this company (AddFolioInvestorAdvisor → CreateInvestorAccessForInvestorAdvisor).
  def known_advisor_user(email)
    return nil if email.blank?

    entity = current_user.entity
    InvestorAccess.find_by(entity_id: entity.id, email:, is_investor_advisor: true)&.user ||
      InvestorAdvisor.find_by(entity_id: entity.id, email:)&.user
  end

  def success_message(result)
    created = ["Stakeholder", ("user" if result.investor_access), "KYC", ("commitment" if result.capital_commitment),
               ("investor advisor" if result.investor_advisor)].compact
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
