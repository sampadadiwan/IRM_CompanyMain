# US eligibility answers of a KYC: sent by the investor or recorded by the fund, then accepted or rejected
# (us-spv-investor-onboarding, design card ②). The KYC comes from the route, never from the form.
class EligibilityDeclarationsController < ApplicationController
  before_action :set_investor_kyc, except: :show
  before_action :set_declaration, only: %i[accept reject wording]
  after_action :verify_authorized

  # A declaration is read on its KYC's page
  def show
    @declaration = InvestorEligibilityDeclaration.find(params[:id])
    authorize @declaration
    redirect_to investor_kyc_path(@declaration.investor_kyc_id, anchor: "eligibility_card")
  end

  # H18 — asked in the words of the SPV it is for; before any commitment, in CapHive's standard ones
  def new
    @declaration = InvestorEligibilityDeclaration.new(investor_kyc: @investor_kyc, fund: chosen_spv)
    authorize @declaration
  end

  # What the investor read and chose, word for word
  def wording; end

  # H1, H4 — the declaration, its evidence and a first residence are saved together or not at all
  def create
    @declaration = InvestorEligibilityDeclaration.new(declaration_params)
    @declaration.assign_attributes(investor_kyc: @investor_kyc, fund: chosen_spv, declared_by: current_user, entity_id: @investor_kyc.entity_id)
    authorize @declaration
    return ask_to_read_again unless params[:wording_digest] == DeclarationWording.digest(@declaration.shown)

    EligibilityEvidence.attach(@declaration, params[:investor_eligibility_declaration], name: "Eligibility evidence", user: current_user)

    if save_with_residency
      SpvEligibilityNotifier.declaration_submitted(@declaration) if current_user.curr_role_investor?
      redirect_to investor_kyc_path(@investor_kyc, anchor: "eligibility_card"), notice: created_notice
    else
      render :new, status: :unprocessable_entity
    end
  end

  # H3 — the reviewer also says how the investor counts towards the SPV's limits
  def accept
    decide("accepted", excluded: params[:excluded_from_headcount] == "1", affiliate: params[:gp_affiliate] == "1",
                       look_through: params[:look_through_count])
  end

  # E6
  def reject
    decide("rejected")
  end

  private

  def set_investor_kyc
    @investor_kyc = policy_scope(InvestorKyc).find(params[:investor_kyc_id])
    @bread_crumbs = { KYCs: investor_kycs_path, "#{@investor_kyc.full_name}": investor_kyc_path(@investor_kyc), 'Eligibility declaration': nil }
  end

  # X15 — only an SPV this KYC is in; nil when none was named
  def chosen_spv
    KycSpvs.new(@investor_kyc, current_user).funds.find(params[:fund_id]) if params[:fund_id].present?
  end

  # E36 — the firm changed the words after the form was opened: nobody is recorded as agreeing to words they did not see
  def ask_to_read_again
    @declaration.errors.add(:base, "The fund changed the wording while you were answering. Please read it again and answer")
    render :new, status: :unprocessable_entity
  end

  # X3 — found only under its own KYC
  def set_declaration
    @declaration = InvestorEligibilityDeclaration.where(investor_kyc_id: @investor_kyc.id).find(params[:id])
    authorize @declaration
  end

  # The status, the reviewer, the expiry and the two exclusions are never read here: only a review sets them (X2)
  def declaration_params
    params.expect(investor_eligibility_declaration: %i[accredited_basis qp_basis benefit_plan borrowed_to_invest disqualifying_event
                                                       look_through_count country_code us_state_code])
  end

  def save_with_residency
    # A person counts as one, whatever was posted
    @declaration.look_through_count = 1 if @investor_kyc.individual?
    saved = false
    ActiveRecord::Base.transaction do
      saved = save_residency && @declaration.save
      raise ActiveRecord::Rollback unless saved
    end
    saved
  end

  # Only while the KYC has none, even once it is verified; a filled-in residence is changed on the KYC itself
  def save_residency
    return true if @investor_kyc.country_code.present?

    residency = declaration_params.slice(:country_code, :us_state_code)
    @investor_kyc.assign_attributes(residency)
    if @investor_kyc.country_code.blank?
      @declaration.errors.add(:base, "Country of residence must be chosen")
      return false
    end
    # validate: false — an older KYC may lack other details; the residence itself is checked on every save (UsTaxIdentity)
    return true if @investor_kyc.save(validate: false)

    @investor_kyc.errors.full_messages.each { |message| @declaration.errors.add(:base, message) }
    false
  end

  def decide(decision, **)
    @declaration.review!(decision:, user: current_user, note: params[:review_note], **)
    redirect_to investor_kyc_path(@investor_kyc, anchor: "eligibility_card"), notice: "Declaration #{decision}."
  rescue ActiveRecord::RecordInvalid
    redirect_to investor_kyc_path(@investor_kyc, anchor: "eligibility_card"), alert: @declaration.errors.full_messages.to_sentence
  end

  def created_notice
    current_user.curr_role_investor? ? "Sent to the fund for review." : "Declaration recorded. A KYC approver must accept it."
  end
end
