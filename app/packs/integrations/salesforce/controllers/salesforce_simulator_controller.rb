# The simulated Salesforce's console tools (salesforce-connector card ⑧): fundraising marks an
# opportunity Closed Won, as Anika would in Salesforce. Access as the console (simulated-systems D6).
# Worked example H14.
class SalesforceSimulatorController < ApplicationController
  before_action :load_connection
  after_action :verify_authorized

  # POST …/salesforce/opportunities/won (record_id)
  def mark_won
    record = @connection.integration_simulated_records.live.of_type("Opportunity").find(params[:record_id])
    fields = record.fields.merge("StageName" => "Closed Won", "IsWon" => "true", "CloseDate" => Time.zone.today.iso8601)
    record.update!(fields: IntegrationSimulatorSchema.for("salesforce").validate!("Opportunity", fields), updated_by: current_user)
    redirect_to integration_simulator_console_path(@connection, tab: "Opportunity"),
                notice: "#{record.fields['Name']} is Closed Won. Sync now on the connection fetches it."
  end

  private

  def load_connection
    @connection = IntegrationConnection.find(params[:connection_id])
    authorize @connection.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise ActiveRecord::RecordNotFound unless @connection.simulated? && @connection.provider == "salesforce"
  end
end
