# Fields tab (integration-field-mapping card ⑧): which object and fields CapHive's figures go to. Load fields
# asks the other system to describe the object; Save checks the mapping against that description first (④) and
# stores it only when it passes; Reset returns to CapHive's default fields. Viewing: matches?; changes: update?
# (X7). The connection comes from the user's policy scope (X8); values are plain strings, never assigned to a model.
class IntegrationFieldMappingsController < ApplicationController
  include IntegrationStreamAlerts

  FRAME = "integration_connection_fields".freeze
  MAX_ROWS = 40

  before_action :set_connection
  after_action :verify_authorized

  def index
    authorize @connection, :matches?
    render partial: "integration_connections/fields", locals: tab_locals
  end

  # POST — the object's fields, so the pickers can list them (X5)
  def describe
    authorize @connection, :update?
    object = params[:object].to_s.strip
    return respond("#{object.truncate(40)} isn't a Salesforce object name", level: :alert) unless object.match?(IntegrationFieldMapping::NAME)

    description = @connection.connector.describe_object(@connection, object)
    return respond("Salesforce has no object #{object}", level: :alert) unless description

    respond(nil, description:, object:)
  rescue IntegrationProvider::Error => e
    respond(e.plain || "#{@connection.provider_label} didn't answer. Try again shortly.", level: :alert)
  end

  # POST — H2, H3, X1–X4
  def save
    authorize @connection, :update?
    object = params[:object].to_s.strip
    settings = { "outbound_object" => object, "external_id_field" => params[:external_id_field].to_s.strip }
    rows = submitted_rows
    result = IntegrationFieldMappingCheck.call(@connection, :outbound, object, rows, settings)
    unless result.ok?
      return respond(result.errors.first, level: :alert, status: :unprocessable_content, errors: result.errors, description: result.description,
                                          object:, draft: rows, external_id: settings["external_id_field"])
    end

    count = IntegrationFieldMapping.save!(@connection, :outbound, rows, settings)
    respond("Field mapping saved (#{count} #{count == 1 ? 'field' : 'fields'})")
  rescue IntegrationProvider::Error => e
    respond(e.plain || "#{@connection.provider_label} didn't answer. Try again shortly.", level: :alert)
  end

  def reset
    authorize @connection, :update?
    IntegrationFieldMapping.reset!(@connection, :outbound)
    respond("Back to CapHive's default fields")
  end

  private

  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:integration_connection_id])
  end

  # rows[0][key], rows[0][external_field], rows[0][fixed_value] (a hash by index) — plain strings only
  def submitted_rows
    raw = params[:rows]
    list = raw.is_a?(ActionController::Parameters) ? raw.values : Array(raw)
    list.first(MAX_ROWS).filter_map do |row|
      next unless row.respond_to?(:[])

      { "key" => row[:key].to_s.first(40), "external_field" => row[:external_field].to_s.strip.first(120), "fixed_value" => row[:fixed_value].to_s.first(255) }
    end
  end

  def tab_locals(description: nil, object: nil, errors: [], draft: nil, external_id: nil)
    effective = IntegrationFieldMapping.effective(@connection, :outbound)
    current = draft&.index_by { |r| r["key"] } || effective.rows.to_h { |r| [r.key, { "external_field" => r.external_field, "fixed_value" => r.fixed_value }] }
    { connection: @connection, effective:, description:, object: object || effective.object, errors:, current:,
      external_id: external_id || effective.external_id_field, conn_policy: policy(@connection), message: nil, level: :notice }
  end

  def respond(message, level: :notice, status: :ok, **locals)
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace(FRAME, partial: "integration_connections/fields", locals: tab_locals(**locals)), message, level, status:)
      end
      format.html { render partial: "integration_connections/fields", locals: tab_locals(**locals).merge(message:, level:), status: }
    end
  end
end
