# A simulated CRM's console tool (crm-connectors-hubspot-dynamics ⑥): fundraising marks a deal won, as they would
# in HubSpot (stage Closed won) or Dynamics 365 (Close as won). The connector says which record type and fields that
# is (#simulated_win). Access as the console (integration-simulated-systems D6). Worked examples HS H14, DY H15.
class IntegrationCrmSimulatorController < ApplicationController
  before_action :load_connection
  after_action :verify_authorized

  # POST …/crm/won (record_id)
  def mark_won
    connector = @connection.connector
    type = connector.simulated_deal_type
    record = @connection.integration_simulated_records.live.of_type(type).find(params[:record_id])
    fields = connector.simulated_win(record.fields)
    record.update!(fields: IntegrationSimulatorSchema.for(@connection.provider).validate!(type, fields), updated_by: current_user)
    redirect_to integration_simulator_console_path(@connection, tab: type),
                notice: "#{connector.simulated_deal_name(record.fields)} is won. Sync now on the connection fetches it."
  end

  private

  def load_connection
    @connection = IntegrationConnection.find(params[:connection_id])
    authorize @connection.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise ActiveRecord::RecordNotFound unless @connection.simulated? && @connection.connector.respond_to?(:simulated_win)
  end
end
