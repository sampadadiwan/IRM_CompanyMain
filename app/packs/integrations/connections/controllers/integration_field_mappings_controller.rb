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
    label = @connection.provider_label
    return respond("#{object.truncate(40)} isn't a #{label} object name", level: :alert) unless object.match?(IntegrationFieldMapping::NAME)

    description = @connection.connector.describe_object(@connection, object)
    return respond("#{label} has no object #{object}", level: :alert) unless description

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

  # POST — FM ⑥ match keys, in order (H4, H5, E6, X9): a field of the CRM's account object for external id and tax id; email
  # (a Contact's) and exact name need none
  def save_keys
    authorize @connection, :update?
    keys = submitted_keys
    errors = IntegrationFieldMappingCheck.match_keys(@connection, keys)
    return respond(errors.first, level: :alert, status: :unprocessable_content, errors:) if errors.any?

    IntegrationFieldMapping.save_settings!(@connection, "match_keys" => keys)
    respond("Match keys saved: #{keys.map { |k| IntegrationMatcher::KEY_LABELS[k['key']] }.join(', then ')}")
  rescue IntegrationProvider::Error => e
    respond(e.plain || "#{@connection.provider_label} didn't answer. Try again shortly.", level: :alert)
  end

  # POST — FM ⑦ inbound (H6, E7, X10): the object won deals come from, what "won" means, and which fields
  # fill a draft commitment
  def save_inbound
    authorize @connection, :update?
    object = params[:inbound_object].to_s.strip.presence || IntegrationFieldCatalogue.defaults(@connection.connector).inbound_object
    settings = { "inbound_object" => object, "won_field" => params[:won_field].to_s.strip, "won_value" => params[:won_value].to_s.strip.first(80) }
    rows = submitted_rows(:inbound_rows)
    result = IntegrationFieldMappingCheck.call(@connection, :inbound, object, rows, settings)
    return respond(result.errors.first, level: :alert, status: :unprocessable_content, errors: result.errors) unless result.ok?

    count = IntegrationFieldMapping.save!(@connection, :inbound, rows, settings)
    respond("Won deals: #{object} where #{settings['won_field']} = #{settings['won_value']}, #{count} fields")
  rescue IntegrationProvider::Error => e
    respond(e.plain || "#{@connection.provider_label} didn't answer. Try again shortly.", level: :alert)
  end

  def reset
    authorize @connection, :update?
    direction = params[:direction] == "inbound" ? :inbound : :outbound
    IntegrationFieldMapping.reset!(@connection, direction)
    respond(direction == :inbound ? "Won deals: back to CapHive's defaults" : "Back to CapHive's default fields")
  end

  private

  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:integration_connection_id])
  end

  # rows[0][key], rows[0][external_field], rows[0][fixed_value] (a hash by index) — plain strings only
  def submitted_rows(name = :rows)
    raw = params[name]
    list = raw.is_a?(ActionController::Parameters) ? raw.values : Array(raw)
    list.first(MAX_ROWS).filter_map do |row|
      next unless row.respond_to?(:[])

      { "key" => row[:key].to_s.first(40), "external_field" => row[:external_field].to_s.strip.first(120), "fixed_value" => row[:fixed_value].to_s.first(255) }
    end
  end

  # match_keys[0][key], match_keys[0][field] … — known keys only, in the order given, each once
  def submitted_keys
    raw = params[:match_keys]
    list = raw.is_a?(ActionController::Parameters) ? raw.values : Array(raw)
    list.first(4).filter_map do |row|
      next unless row.respond_to?(:[]) && IntegrationMatcher::KEY_LABELS.key?(row[:key].to_s)

      entry = { "key" => row[:key].to_s }
      entry["field"] = row[:field].to_s.strip.first(80) if IntegrationMatcher::FIELD_KEYS.include?(entry["key"])
      entry
    end.uniq { |k| k["key"] }
  end

  def tab_locals(description: nil, object: nil, errors: [], draft: nil, external_id: nil)
    effective = IntegrationFieldMapping.effective(@connection, :outbound)
    current = draft&.index_by { |r| r["key"] } || effective.rows.to_h { |r| [r.key, { "external_field" => r.external_field, "fixed_value" => r.fixed_value }] }
    { connection: @connection, effective:, description:, object: object || effective.object, errors:, current:, match_keys: effective.match_keys,
      inbound: IntegrationFieldMapping.effective(@connection, :inbound),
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
