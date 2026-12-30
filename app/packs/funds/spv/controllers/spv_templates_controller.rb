# SPV templates: list, create, edit (design ①). No destroy: a template is archived instead.
class SpvTemplatesController < ApplicationController
  before_action :set_spv_template, only: %i[edit update]

  def index
    authorize SpvTemplate
    @templates = policy_scope(SpvTemplate).includes(:source_fund).order(:archived, :name)
    # Name search only: no new Ransack attributes
    @templates = @templates.where("spv_templates.name like ?", "%#{SpvTemplate.sanitize_sql_like(params[:search])}%") if params[:search].present?
    @bread_crumbs = { SPVs: spvs_path, Templates: nil }
  end

  def new
    @spv_template = SpvTemplate.new(entity_id: current_user.entity_id, market: SpvFund.default_market)
    authorize @spv_template
    setup_form
  end

  def edit
    setup_form
  end

  def create
    # The firm is the signed-in user's, never the request's (mass assignment)
    @spv_template = SpvTemplate.new(spv_template_params.merge(entity_id: current_user.entity_id))
    authorize @spv_template

    if @spv_template.save
      redirect_to spv_templates_path, notice: "SPV template was successfully created."
    else
      setup_form
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if @spv_template.update(spv_template_params)
      redirect_to spv_templates_path, notice: "SPV template was successfully updated."
    else
      setup_form
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def set_spv_template
    @spv_template = SpvTemplate.find(params[:id])
    authorize @spv_template
  end

  # The source fund choices and breadcrumbs of the form
  def setup_form
    @source_funds = Fund.where(entity_id: current_user.entity_id, snapshot: false).order(:name).pluck(:name, :id)
    @bread_crumbs = { SPVs: spvs_path, Templates: spv_templates_path, (@spv_template.persisted? ? "Edit" : "New") => nil }
  end

  def spv_template_params
    params.require(:spv_template).permit(:name, :market, :structure, :formation_state, :exemption, :ic_exemption, :max_investors,
                                         :default_unit_type, :fund_close_name, :folio_id_prefix, :management_fee, :setup_fee,
                                         :carry, :source_fund_id, :archived)
  end
end
