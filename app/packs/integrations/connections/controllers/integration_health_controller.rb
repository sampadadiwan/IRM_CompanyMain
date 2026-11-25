# Connections health across firms for CapHive staff (openspec/changes/integration-health-console H1–H3, X1–X3).
# Read-only: it lists and links; fixing is done by the firm (Reconnect) or by support signed in as them.
class IntegrationHealthController < ApplicationController
  after_action :verify_authorized

  # GET /integrations/health?issue=…&simulated=1&all=1
  def index
    authorize :integration_health, :index?
    # Scoped by firm in the policy (every firm for super, mapped firms for support), not by the client's own entity
    skip_policy_scope
    ids = IntegrationHealthPolicy.new(current_user, :integration_health).entity_ids
    @simulated = params[:simulated] == "1"
    @all = params[:all] == "1"
    rows = IntegrationHealth.rows(entity_ids: ids, simulated: @simulated, all: @all)
    @counts = IntegrationHealth.counts(rows)
    @issue = params[:issue].presence_in(IntegrationHealth::ISSUES.keys)
    @rows = @issue ? rows.select { |row| row.issues.include?(@issue) } : rows
    @bread_crumbs = { Settings: nil, 'Integrations health': nil }
  end
end
