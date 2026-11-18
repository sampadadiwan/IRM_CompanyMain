# Assumptions of a FundScenario. Every change queues a recompute (FundScenario#request_run!);
# the results panel updates over Turbo when it finishes.
class FundScenarioAssumptionsController < ApplicationController
  before_action :set_scenario
  before_action :set_assumption, only: %i[edit update destroy toggle move]
  after_action :verify_authorized
  # The add/edit form loads into the "assumption_form" turbo-frame beside the list
  layout -> { turbo_frame_request? ? false : "modernize" }

  def new
    @assumption = @fund_scenario.assumptions.new(effective_date: @fund_scenario.as_of_date, kind: params[:kind].presence || "exit")
    authorize @assumption
  end

  def edit; end

  def create
    @assumption = @fund_scenario.assumptions.new(assumption_params)
    authorize @assumption
    if @assumption.save
      changed!("#{@assumption.kind_label} added.")
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if @assumption.update(assumption_params)
      changed!("#{@assumption.kind_label} updated.")
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @assumption.destroy
    changed!("#{@assumption.kind_label} removed.")
  end

  def toggle
    @assumption.update_columns(enabled: !@assumption.enabled, updated_at: Time.zone.now)
    changed!(@assumption.enabled ? "#{@assumption.kind_label} switched on." : "#{@assumption.kind_label} switched off.")
  end

  # Swap with the neighbour above (dir=up) or below (dir=down); order matters for Distribute
  def move
    list = @fund_scenario.assumptions.to_a
    idx = list.index(@assumption)
    other = if params[:dir] == "up"
              list[idx - 1] if idx.positive?
            else
              list[idx + 1]
            end
    if other
      FundScenarioAssumption.transaction do
        list.each_with_index { |a, i| a.update_columns(position: i + 1) }
        a_pos = idx + 1
        b_pos = list.index(other) + 1
        @assumption.update_columns(position: b_pos)
        other.update_columns(position: a_pos)
      end
    end
    changed!("Order changed.")
  end

  private

  # Every change: recompute, then (Turbo) replace the list and the results panel and close the form,
  # or (no JS) go back to the scenario page
  def changed!(notice)
    @fund_scenario.assumptions.reset
    @fund_scenario.touch
    @fund_scenario.request_run!(user_id: current_user.id)
    @notice = notice
    respond_to do |format|
      format.turbo_stream { render "fund_scenario_assumptions/changed" }
      format.html { redirect_to fund_scenario_path(@fund_scenario), notice:, status: :see_other }
    end
  end

  def set_scenario
    @fund_scenario = policy_scope(FundScenario).find(params[:fund_scenario_id])
  end

  def set_assumption
    @assumption = @fund_scenario.assumptions.find(params[:id])
    authorize @assumption
  end

  def assumption_params
    permitted = params.require(:fund_scenario_assumption).permit(:kind, :portfolio_company_id, :investment_instrument_id, :effective_date, :notes,
                                                                 params: FundScenarioAssumption::PARAM_KEYS)
    unless FundScenarioAssumption::COMPANY_KINDS.include?(permitted[:kind] || @assumption&.kind)
      permitted[:portfolio_company_id] = nil
      permitted[:investment_instrument_id] = nil
    end
    permitted
  end
end
