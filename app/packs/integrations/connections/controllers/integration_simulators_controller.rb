# The Simulators page (design D17): CapHive staff pick an entity and, per connector tab, create a
# simulated connection, make it fail, recover it or remove it — the same IntegrationSimulation the
# integrations:simulate:* rake tasks use. Only simulated connections are ever listed or changed.
# GETs only read (DatabaseSelector runs them read-only); every change is a POST.
# Worked examples H21–H23, E47–E49, X20–X23 (business-rules § 8).
class IntegrationSimulatorsController < ApplicationController
  include IntegrationStreamAlerts

  after_action :verify_authorized

  rescue_from IntegrationProviders::Unknown do
    skip_authorization
    head :not_found
  end

  # GET /integration_simulators?entity_id=…
  def index
    authorize :integration_simulator, :index?
    # No tenant list here: the page finds one entity by id and authorizes it with simulate? below, and
    # each tab reads only that entity's simulated rows after load_entity authorizes it (D17).
    skip_policy_scope
    @tabs = IntegrationSimulators.tabs
    # Staff choose an entity; a firm's company admin always works on their own (H24)
    @choose_entity = policy(:integration_simulator).choose_entity?
    @entity_id = @choose_entity ? params[:entity_id].presence : current_user.entity_id
    @entity = Entity.find_by(id: @entity_id) if @entity_id
    @entity_allowed = @entity && policy_for(@entity).simulate?
    @bread_crumbs = if @choose_entity
                      { Settings: nil, Simulators: nil }
                    else
                      { Settings: nil, Integrations: integration_connections_path, Simulators: nil }
                    end
  end

  # GET /integration_simulators/tab/:provider?entity_id=… (lazy tab pane)
  def tab
    @tab = IntegrationSimulators.fetch(params[:provider])
    @entity = load_entity
    render partial: "integration_simulators/tab_frame", locals: { tab: @tab, entity: @entity }
  end

  # H21 — create a simulated connection for the entity
  def connect
    run(:connect) { |sim| sim.connect(@tab.key, @entity.id) }
  end

  # H22 — make one of its simulated connections fail (refused | transient)
  # (named simulate_failure: an action called `fail` would shadow Kernel#fail in the controller)
  def simulate_failure
    run(:fail) { |sim| sim.fail(simulated_connection_id, params[:mode].to_s) }
  end

  def recover
    run(:recover) { |sim| sim.recover(simulated_connection_id) }
  end

  # H23 — remove (disconnect) a simulated connection
  def remove
    run(:remove) { |sim| sim.remove(simulated_connection_id) }
  end

  private

  def policy_for(entity)
    IntegrationSimulatorPolicy.new(current_user, entity)
  end

  # X22 — a support user can only act on entities they are mapped to
  def load_entity
    entity = Entity.find_by(id: params[:entity_id])
    raise ActiveRecord::RecordNotFound unless entity

    authorize entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    entity
  end

  # X23 — only a simulated connection of this entity and this connector can be driven from here
  def simulated_connection_id
    connection = IntegrationConnection.find_by(id: params[:connection_id], entity_id: @entity.id, provider: @tab.key)
    raise IntegrationSimulation::Error, "That is not a simulated #{@tab.label} connection of #{@entity.name}" unless connection&.simulated?

    connection.id
  end

  def run(_action)
    @tab = IntegrationSimulators.fetch(params[:provider])
    @entity = load_entity
    simulation = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: current_user)
    level, message = begin
      [:notice, yield(simulation).message]
    rescue IntegrationSimulation::Error => e
      [:alert, e.message]
    end
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace(@tab.frame_id, partial: "integration_simulators/tab_frame",
                                                           locals: { tab: @tab, entity: @entity }), message, level)
      end
      format.html do
        redirect_to integration_simulators_path(entity_id: @entity.id, anchor: "simulator-#{@tab.key}"), level => message
      end
    end
  end
end
