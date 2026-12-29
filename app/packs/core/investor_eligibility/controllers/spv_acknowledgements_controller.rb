# The acknowledgement checkboxes of one US SPV, as one investing entity ticks them and as anyone reads them afterwards
# (us-spv-investor-onboarding, design card ⑧). The KYC and the SPV both come from the route.
class SpvAcknowledgementsController < ApplicationController
  before_action :set_acknowledgement
  after_action :verify_authorized

  def show
    load_statements
  end

  # H19 — every open checkbox is answered at once
  def create
    load_statements
    # E36 — only the words on the page they came from can be agreed to
    error = if params[:shown] == @shown
              SpvAcknowledgement.answer(fund: @fund, investor_kyc: @investor_kyc, user: current_user, checkboxes: @open, ticked: Array(params[:ticked]).map(&:to_s))
            else
              "The fund changed these statements while you were reading. Please read them again"
            end
    return redirect_to(investor_kyc_path(@investor_kyc, anchor: "eligibility_card"), notice: "Your answers for #{@fund.name} are saved.") if error.nil?

    @error = error
    render :show, status: :unprocessable_entity
  end

  private

  def set_acknowledgement
    @investor_kyc = policy_scope(InvestorKyc).find(params[:investor_kyc_id])
    # X15 — found only among the SPVs this KYC is in
    @fund = KycSpvs.new(@investor_kyc, current_user).funds.find(params[:fund_id])
    @acknowledgement = SpvAcknowledgement.new(investor_kyc: @investor_kyc, fund: @fund)
    authorize @acknowledgement
    @bread_crumbs = { KYCs: investor_kycs_path, "#{@investor_kyc.full_name}": investor_kyc_path(@investor_kyc), Statements: nil }
  end

  def load_statements
    @answers = SpvAcknowledgement.where(fund: @fund, investor_kyc: @investor_kyc).includes(:answered_by).order(:id).to_a
    @open = SpvAcknowledgement.open(SpvDeclarationRule.new(@fund).wording.checkboxes, @answers)
    @shown = DeclarationWording.text_digest(JSON.generate(@open.map { |box| box.values_at("text", "required") }))
  end
end
