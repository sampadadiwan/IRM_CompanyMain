# Scenario Studio (see FundScenario). Staff only; employee access follows the fund's access rights.
class FundScenariosController < ApplicationController
  before_action :set_fund_scenario, only: %i[show edit update destroy run publish duplicate flows sensitivity compute_sensitivity]
  after_action :verify_authorized
  # Tabs (Cash flows, Sensitivity, Compare) load these actions into turbo-frames: frame requests get no layout
  layout -> { turbo_frame_request? ? false : "modernize" }

  TABS = %w[scenario flows sensitivity compare].freeze

  def index
    authorize FundScenario
    @fund = policy_scope(Fund).find(params[:fund_id]) if params[:fund_id].present?
    @fund_scenarios = policy_scope(FundScenario).includes(:fund, :user, :assumptions).order(updated_at: :desc)
    @fund_scenarios = @fund_scenarios.where(fund_id: @fund.id) if @fund
    @fund_scenarios = @fund_scenarios.to_a
    # Latest successful result per scenario in one query, not one per row
    # (newest by id - each run adds a row and carries JSON, so never load the history)
    latest_ids = FundScenarioResult.where(fund_scenario_id: @fund_scenarios.map(&:id), status: "ok")
                                   .group(:fund_scenario_id).select("MAX(id)")
    @last_results = FundScenarioResult.where(id: latest_ids).index_by(&:fund_scenario_id)
    # Published-ratio counts for the per-row delete confirmations, one grouped query
    @ratio_counts = FundRatio.where(computation_context_type: "FundScenario", computation_context_id: @fund_scenarios.map(&:id))
                             .group(:computation_context_id).count
  end

  # GETs read from the replica with writes prevented (config/initializers/multi_db.rb), so show never
  # queues a computation; create/update/assumption changes do, and the panel offers a Compute button.
  def show
    @tab = TABS.include?(params[:tab]) ? params[:tab] : "scenario"
    @add_kind = params[:kind].presence if params[:add]
    respond_to do |format|
      format.html
      # One scenario with all its details; prints saved results only
      format.pdf { send_scenario_pdf }
    end
  end

  def new
    fund = policy_scope(Fund).find(params[:fund_id])
    @starter = FundScenariosHelper::SCENARIO_STARTERS[params[:starter]]
    @fund_scenario = FundScenario.new(fund:, entity_id: fund.entity_id, user: current_user, as_of_date: Time.zone.today,
                                      name: @starter&.dig(:name))
    authorize @fund_scenario
  end

  def edit; end

  def create
    fund = policy_scope(Fund).find(fund_scenario_params[:fund_id])
    @fund_scenario = FundScenario.new(fund_scenario_params.merge(fund:, entity_id: fund.entity_id, user: current_user))
    authorize @fund_scenario
    if @fund_scenario.save
      @fund_scenario.request_run!(user_id: current_user.id)
      start_kind = params[:start_kind].presence_in(FundScenarioAssumption::KINDS.keys)
      redirect_to fund_scenario_path(@fund_scenario, add: 1, kind: start_kind), notice: "Scenario created. Add its first assumption.", status: :see_other
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if @fund_scenario.update(fund_scenario_params.except(:fund_id))
      @fund_scenario.request_run!(user_id: current_user.id)
      redirect_to @fund_scenario, notice: "Scenario updated.", status: :see_other
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    fund_id = @fund_scenario.fund_id
    @fund_scenario.destroy
    redirect_to fund_scenarios_path(fund_id:), notice: "Scenario deleted, with any ratios it published.", status: :see_other
  end

  def run
    @fund_scenario.request_run!(user_id: current_user.id, force: true)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [
          turbo_stream.replace(helpers.dom_id(@fund_scenario, :results), partial: "fund_scenarios/results", locals: { fund_scenario: @fund_scenario }),
          turbo_stream.update("user_alert", partial: "layouts/alerts", locals: { notice: "Computing with the latest fund data." })
        ]
      end
      format.html { redirect_to @fund_scenario, notice: "Computing with the latest fund data.", status: :see_other }
    end
  end

  def publish
    ratios = FundScenarioPublisher.new(@fund_scenario).call
    redirect_to @fund_scenario, notice: "Published #{ratios.size} ratios labelled \"#{@fund_scenario.name.first(40)}\".", status: :see_other
  rescue FundScenarioPublisher::NotCurrent => e
    redirect_to @fund_scenario, alert: e.message, status: :see_other
  end

  def duplicate
    copy = @fund_scenario.dup
    copy.assign_attributes(name: "#{@fund_scenario.name.first(92)} (copy)", user: current_user, status: "draft",
                           published_at: nil, published_digest: nil, sensitivity: nil)
    FundScenario.transaction do
      copy.save!
      @fund_scenario.assumptions.each do |a|
        copy.assumptions.create!(a.attributes.except("id", "fund_scenario_id", "created_at", "updated_at"))
      end
    end
    copy.request_run!(user_id: current_user.id)
    redirect_to copy, notice: "Duplicated. You're now editing the copy.", status: :see_other
  end

  def compare
    authorize FundScenario, :index?
    ids = Array(params[:ids]).first(4)
    @fund_scenarios = policy_scope(FundScenario).where(id: ids).includes(:fund, assumptions: :portfolio_company).to_a
    @fund_scenarios.select! { |s| policy(s).show? }
    if @fund_scenarios.map(&:fund_id).uniq.size > 1
      redirect_to fund_scenarios_path, alert: "Compare scenarios of one fund at a time."
      return
    end
    @fund = @fund_scenarios.first&.fund
  end

  # Cash flows behind the fund IRR, or one company's IRR (?company_id=). Read from the result the
  # background job saved - never rebuilt here, since that means reading the fund's whole ledger.
  def flows
    @company_id = params[:company_id].presence&.to_i
    current = @fund_scenario.current_result
    @result = current&.ok? ? current : @fund_scenario.last_ok_result
    @out_of_date = @result && @result != current
    stored = @result&.flows || {}
    part = @company_id ? stored.dig("companies", @company_id.to_s) : stored["fund"]
    @flows = part ? { base: FundScenarioFlows.load(part["base"]), scenario: FundScenarioFlows.load(part["scenario"]) } : nil
    @company_name = @result.base_companies.dig(@company_id.to_s, "name") if @company_id && @result
  end

  def sensitivity
    @exits = @fund_scenario.assumptions.select { |a| a.kind == "exit" }
  end

  def compute_sensitivity
    assumption = @fund_scenario.assumptions.find(params[:assumption_id])
    @fund_scenario.update_columns(sensitivity: { "pending" => true, "assumption_id" => assumption.id })
    if Rails.env.test?
      FundScenarioSensitivityJob.perform_now(@fund_scenario.id, assumption.id, current_user.id)
    else
      FundScenarioSensitivityJob.perform_later(@fund_scenario.id, assumption.id, current_user.id)
    end
    redirect_to sensitivity_fund_scenario_path(@fund_scenario), status: :see_other
  end

  private

  def send_scenario_pdf
    pdf = FundScenarioPdf.new(@fund_scenario)
    return redirect_to(@fund_scenario, alert: "There are no computed results to download yet. Compute the scenario first, then try again.") unless pdf.result

    send_data pdf.render, filename: pdf.filename, type: "application/pdf", disposition: "attachment"
  end

  def set_fund_scenario
    @fund_scenario = policy_scope(FundScenario).find(params[:id])
    authorize @fund_scenario
  end

  def fund_scenario_params
    params.require(:fund_scenario).permit(:fund_id, :name, :description, :as_of_date)
  end
end
