# The Scenarios tab of the Simulators page (integration-showcase, card ⑥): prepare a firm's showcase,
# then step through or run scripted scenarios that show CapHive and the simulated vendor side by side.
# Access: the Simulators rule on the entity (D6). GETs only read; every change is a POST.
# Worked examples H1–H4, E1, E2, X1, X2.
class IntegrationShowcaseScenariosController < ApplicationController
  include IntegrationStreamAlerts

  FRAME = "integration_simulator_scenarios".freeze

  before_action :load_entity
  after_action :verify_authorized

  rescue_from IntegrationShowcaseCatalogue::Unknown do
    head :not_found
  end

  # A scenario that isn't ready (e.g. the showcase isn't prepared) is refused with the reason
  rescue_from IntegrationShowcaseScenario::Failed do |error|
    @message = "This scenario isn't ready: #{error.got}"
    @level = :alert
    render_frame
  end

  # GET /integration_simulators/scenarios?entity_id=
  def index
    # One entity, authorized with simulate? in load_entity; the tab lists the catalogue, not records
    # from a tenant scope (same as IntegrationSimulatorsController#index, D17)
    skip_policy_scope
    render partial: "integration_showcase_scenarios/scenarios", locals: frame_locals
  end

  # POST /integration_simulators/scenarios/prepare — H1, E1
  def prepare
    showcase = IntegrationShowcase.find_by(entity_id: @entity.id)
    if showcase&.complete? # E1; a firm prepared before M2/M3 can Prepare again to add the newer systems
      @message = "Showcase already prepared (#{IntegrationShowcaseSeed::FUND_NAME})"
    else
      IntegrationShowcase.find_or_create_by!(entity: @entity) do |s|
        s.data = {}
        s.prepared_by = current_user
      end
                         .update!(status: "preparing", error_message: nil)
      IntegrationShowcasePrepareJob.perform_later(@entity.id, current_user.id)
      @message = "Preparing the showcase — this takes a few seconds. Refresh the tab to see it."
    end
    render_frame
  end

  # POST /integration_simulators/scenarios/:key/step — H3
  def step
    run = IntegrationShowcaseRunner.run_for(entity: @entity, key: scenario_key, user: current_user)
    IntegrationShowcaseRunner.step!(run, user: current_user)
    render_frame
  rescue IntegrationShowcaseRunner::Busy => e
    @message = e.message
    @level = :alert
    render_frame
  end

  # POST /integration_simulators/scenarios/:key/run_all — H4
  def run_all
    run = IntegrationShowcaseRunner.run_for(entity: @entity, key: scenario_key, user: current_user)
    IntegrationShowcaseRunner.run_all!(run, user: current_user)
    render_frame
  rescue IntegrationShowcaseRunner::Busy => e
    @message = e.message
    @level = :alert
    render_frame
  end

  # POST /integration_simulators/scenarios/:key/reset — E2
  def reset
    run = IntegrationShowcaseRunner.run_for(entity: @entity, key: scenario_key, user: current_user)
    IntegrationShowcaseRunner.reset!(run, user: current_user)
    render_frame
  end

  private

  # X2 — the Simulators rule on the entity (own firm for admins; staff for mapped firms)
  def load_entity
    @entity = Entity.find(params[:entity_id])
    authorize @entity, :simulate?, policy_class: IntegrationSimulatorPolicy
  end

  def scenario_key
    IntegrationShowcaseCatalogue.fetch(params[:key]).key
  end

  def frame_locals
    showcase = IntegrationShowcase.find_by(entity_id: @entity.id)
    runs = IntegrationShowcaseRun.where(entity_id: @entity.id).order(:id).index_by(&:scenario_key)
    { entity: @entity, showcase:, entries: IntegrationShowcaseCatalogue.entries, runs: }
  end

  # Turbo: replace the tab with the flash; plain HTML: redirect to the page carrying the flash
  def render_frame
    level = @level || :notice
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace(FRAME, partial: "integration_showcase_scenarios/scenarios", locals: frame_locals), @message, level)
      end
      format.html do
        flash[level] = @message if @message
        redirect_to integration_simulators_path(entity_id: @entity.id, anchor: "simulator-scenarios")
      end
    end
  end
end
