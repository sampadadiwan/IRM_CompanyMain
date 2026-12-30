# The SPVs list and "New SPV" from a template (design ②, ⑦). An SPV's own page is its fund page.
class SpvsController < ApplicationController
  def index
    authorize :spv, :index?
    funds = policy_scope(Fund).where(vehicle_type: "spv")
    funds = funds.where("funds.name like ?", "%#{Fund.sanitize_sql_like(params[:search])}%") if params[:search].present?
    @funds = funds.includes(:spv_setting).order(:name)
    # One grouped query for "investors against cap", not one per row. By id subquery: the scope may join access rights
    ids = funds.reselect(:id)
    @investor_counts = CapitalCommitment.where(fund_id: ids).group(:fund_id).distinct.count(:investor_id)
    @bread_crumbs = { SPVs: nil }
  end

  def new
    authorize :spv, :create?
    setup_form
  end

  def create
    authorize :spv, :create?
    # X7 — the template is read through the scope, so another firm's id finds nothing
    template = policy_scope(SpvTemplate).active.find(params[:spv_template_id])
    result = create_spv(template)

    if result.success?
      redirect_to fund_path(result.fund), notice: "SPV was successfully created."
    else
      @errors = result.errors
      setup_form
      render :new, status: :unprocessable_entity
    end
  end

  # Old links only: an SPV's facts are a step of its fund's Edit form (H14). :id is the fund
  def edit
    setting = SpvSetting.find_by!(fund_id: params[:id])
    authorize setting
    redirect_to edit_fund_path(setting.fund_id)
  end

  private

  # All or nothing: the fund, its settings and documents
  def create_spv(template)
    result = nil
    DeferJobsToCommit.during do
      ActiveRecord::Base.transaction(requires_new: true) do
        result = if params[:name].blank?
                   SpvFactory::Result.new(nil, ["SPV name can't be blank"])
                 else
                   SpvFactory.call(template:, name: params[:name], currency: current_user.entity.currency, user: current_user,
                                   target_company: params[:target_company], ein: params[:ein])
                 end
        raise ActiveRecord::Rollback unless result.success?
      end
    end
    result
  end

  def setup_form
    @templates = policy_scope(SpvTemplate).active.order(:name)
    @bread_crumbs = { SPVs: spvs_path, 'New SPV': nil }
  end
end
