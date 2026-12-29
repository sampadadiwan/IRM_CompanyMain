# The declaration settings of an SPV template, and of one SPV (openspec/changes/us-spv-investor-onboarding, design card ⑧):
# the statement, the words of every question and choice, the checkboxes, how long a declaration lasts and whether one
# already on file is taken. One screen for both: an SPV starts with a copy of its template's.
class SpvDeclarationTermsController < ApplicationController
  before_action :set_owner
  after_action :verify_authorized

  def edit; end

  def update
    form = params.expect(declaration: [:intro, :valid_months, :reuse, { questions: {}, choices: {}, checkboxes: {} }])
    @owner.assign_attributes(declaration_terms: DeclarationWording.from_form(form), declaration_valid_months: form[:valid_months],
                             declaration_reuse: form[:reuse] == "1")
    if @owner.save
      redirect_to(@fund ? fund_path(@fund) : spv_templates_path, notice: "Declaration settings were successfully updated.")
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private

  # Company admins only, of the firm that owns the template or SPV (SpvTemplatePolicy, SpvSettingPolicy)
  def set_owner
    if params[:spv_id]
      @fund = Fund.find(params[:spv_id])
      @owner = SpvSetting.find_by!(fund_id: @fund.id)
      @bread_crumbs = { SPVs: spvs_path, @fund.name.to_s => fund_path(@fund), Declaration: nil }
    else
      @owner = SpvTemplate.find(params[:spv_template_id])
      @bread_crumbs = { SPVs: spvs_path, Templates: spv_templates_path, "Declaration of #{@owner.name}": nil }
    end
    authorize @owner, :declaration?
  end
end
