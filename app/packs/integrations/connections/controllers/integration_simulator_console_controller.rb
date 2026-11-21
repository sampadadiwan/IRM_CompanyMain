# The console of one simulated connection (integration-simulated-systems, card ⑧): its fake vendor
# product's records (Slack: channels, users, messages), the API call log, faults and reset.
# Only simulated connections; access follows the Simulators rule on the connection's entity (D6).
# GETs only read; every change is a POST / PATCH / DELETE. Worked examples H3–H6, E1–E5, E10, E14,
# X5–X10.
class IntegrationSimulatorConsoleController < ApplicationController
  PAGE = 25
  FRAME = "integration_simulator_console".freeze

  before_action :load_connection
  after_action :verify_authorized

  # GET …/console — the page with lazy tabs
  def show
    @schema = schema
    @bread_crumbs = { Integrations: integration_connections_path,
                      Simulators: integration_simulators_path(entity_id: @connection.entity_id), Console: nil }
  end

  # GET …/console/records?record_type= — one record type's grid (frame)
  def records
    render partial: "integration_simulator_console/records", locals: records_locals
  end

  # POST …/console/records — H6, E1–E5
  def create_record
    IntegrationSimulatedRecord.write!(@connection, record_type, record_params, origin: "console", user: current_user)
    respond_records("Record saved")
  rescue IntegrationSimulatorSchema::Invalid => e
    respond_records(e.message, level: :alert)
  end

  # PATCH …/console/records/:record_id — H6
  def update_record
    find_record.update_fields!(record_params, user: current_user)
    respond_records("Record saved")
  rescue IntegrationSimulatorSchema::Invalid => e
    respond_records(e.message, level: :alert)
  end

  # DELETE …/console/records/:record_id — H6
  def destroy_record
    find_record.update!(deleted_at: Time.current, updated_by: current_user)
    respond_records("Record deleted")
  end

  # GET …/console/api_calls — H4 (frame)
  def api_calls
    calls = @connection.integration_simulated_api_calls.newest_first
    @page = [params[:page].to_i, 1].max
    render partial: "integration_simulator_console/api_calls",
           locals: { connection: @connection, calls: calls.offset((@page - 1) * PAGE).limit(PAGE).to_a, page: @page,
                     more: calls.offset(@page * PAGE).exists? }
  end

  # GET …/console/faults (frame)
  def faults
    render partial: "integration_simulator_console/faults", locals: { connection: @connection, schema: schema }
  end

  # POST …/console/fault — E10, E11, X5, X7
  def set_fault
    fault = IntegrationSimulatorFault.set!(@connection, kind: params[:kind], scope: params[:scope], field: params[:field])
    message = fault["scope"] == "next" ? "Next call will fail: #{IntegrationSimulatorFault.describe(fault)}" : "Every call will fail until you clear the fault"
    respond_faults(message)
  rescue IntegrationSimulatorFault::Invalid => e
    respond_faults(e.message, level: :alert)
  end

  # DELETE …/console/fault — E10
  def clear_fault
    IntegrationSimulatorFault.clear!(@connection)
    respond_faults("Fault cleared")
  end

  # POST …/console/reset — H5
  def reset
    IntegrationSimulatedRecord.reset!(@connection)
    redirect_to integration_simulator_console_path(@connection), notice: "Reset to starting data"
  end

  private

  # X8 — only simulated connections; X9, X10 — the Simulators rule on the connection's entity
  def load_connection
    @connection = IntegrationConnection.find(params[:connection_id])
    authorize @connection.entity, :simulate?, policy_class: IntegrationSimulatorPolicy
    raise ActiveRecord::RecordNotFound unless @connection.simulated?
  end

  def schema
    IntegrationSimulatorSchema.for(@connection.provider)
  end

  # X6 — only the schema's record types
  def record_type
    type = params[:record_type].to_s
    raise ActiveRecord::RecordNotFound unless schema.record_types.include?(type)

    type
  end

  # E4 — submitted keys are passed to the record rules as plain data (at most 50), so an undeclared
  # field is refused with a message rather than silently dropped. Nothing here reaches a model's
  # attributes: the rules return only declared fields, stored inside the JSON `fields` column.
  def record_params
    raw = params[:record]
    return {} unless raw.respond_to?(:to_unsafe_h)

    raw.to_unsafe_h.first(50).to_h { |key, value| [key.to_s, value.to_s] }
  end

  def find_record
    @connection.integration_simulated_records.live.find(params[:record_id])
  end

  def records_locals
    type = record_type
    scope = @connection.integration_simulated_records.live.of_type(type).order(updated_at: :desc, id: :desc)
    page = [params[:page].to_i, 1].max
    { connection: @connection, schema:, record_type: type, page:,
      records: scope.includes(:created_by, :updated_by).offset((page - 1) * PAGE).limit(PAGE).to_a,
      more: scope.offset(page * PAGE).exists?, editing_id: params[:edit].to_i }
  end

  def respond_records(message, level: :notice)
    respond_to do |format|
      format.turbo_stream do
        flash.now[level] = message
        render turbo_stream: turbo_stream.replace("#{FRAME}_records_#{params[:record_type]}",
                                                  partial: "integration_simulator_console/records", locals: records_locals)
      end
      format.html { redirect_to integration_simulator_console_path(@connection, tab: params[:record_type]), level => message }
    end
  end

  def respond_faults(message, level: :notice)
    respond_to do |format|
      format.turbo_stream do
        flash.now[level] = message
        render turbo_stream: turbo_stream.replace("#{FRAME}_faults", partial: "integration_simulator_console/faults",
                                                                     locals: { connection: @connection.reload, schema: })
      end
      format.html { redirect_to integration_simulator_console_path(@connection, tab: "faults"), level => message }
    end
  end
end
