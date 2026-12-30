# The W-9 / W-8 forms of a KYC (us-spv-investor-onboarding, design card ②). The KYC comes from the route.
class InvestorTaxFormsController < ApplicationController
  before_action :set_investor_kyc, except: :show
  after_action :verify_authorized

  # X5 — the policy asks the KYC's own rule
  def show
    @tax_form = InvestorTaxForm.find(params[:id])
    authorize @tax_form
    @investor_kyc = @tax_form.investor_kyc
    set_bread_crumbs
  end

  def new
    @tax_form = InvestorTaxForm.new(investor_kyc: @investor_kyc, form_kind: params[:form_kind])
    authorize @tax_form
  end

  # H6 — the form, its PDF and, when the KYC has none yet, the tax ID are saved together
  def create
    @tax_form = InvestorTaxForm.new(tax_form_params.except(:tax_id))
    @tax_form.assign_attributes(investor_kyc: @investor_kyc, created_by: current_user, entity_id: @investor_kyc.entity_id)
    authorize @tax_form
    EligibilityEvidence.attach(@tax_form, params[:investor_tax_form], name: @tax_form.kind_label.to_s, user: current_user)

    if save_with_tax_id
      redirect_to investor_kyc_path(@investor_kyc, anchor: "eligibility_card"), notice: "#{@tax_form.kind_label} added."
    else
      # Never shown back: the tax ID is typed again
      @investor_kyc.restore_attributes(["PAN"])
      render :new, status: :unprocessable_entity
    end
  end

  private

  def set_investor_kyc
    @investor_kyc = policy_scope(InvestorKyc).find(params[:investor_kyc_id])
    set_bread_crumbs
  end

  def set_bread_crumbs
    @bread_crumbs = { KYCs: investor_kycs_path, "#{@investor_kyc.full_name}": investor_kyc_path(@investor_kyc), 'Tax form': nil }
  end

  def tax_form_params
    params.expect(investor_tax_form: %i[form_kind tin_type signed_on treaty_country fatca_status tax_id])
  end

  def save_with_tax_id
    saved = false
    ActiveRecord::Base.transaction do
      # A tax ID already on the KYC is never changed from here. PAN is its column on every site
      @investor_kyc.PAN = tax_form_params[:tax_id] if @investor_kyc.PAN.blank?
      saved = tax_id_fits? && @tax_form.valid? && @investor_kyc.save(validate: false) && @tax_form.save
      raise ActiveRecord::Rollback unless saved
    end
    saved
  end

  def tax_id_fits?
    return true if @investor_kyc.PAN.to_s.length <= UsTaxIdentity::TAX_ID_MAX_LENGTH

    @tax_form.errors.add(:base, "Tax ID is too long")
    false
  end
end
