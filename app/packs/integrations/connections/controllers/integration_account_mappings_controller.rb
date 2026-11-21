# Mapping tab (xero-connector card ⑤): the other system's accounts and the company KPI each feeds;
# Suggest (by account type) → Confirm; one row at a time (a KPI, Ignore, Not mapped); Add standard KPIs.
# Viewing: mapping?; every change: update? (X7). Targets are checked against the connection's company (X6).
class IntegrationAccountMappingsController < ApplicationController
  include IntegrationStreamAlerts

  FRAME = "integration_connection_mapping".freeze
  BATCH = 200

  before_action :set_connection
  after_action :verify_authorized

  def index
    authorize @connection, :mapping?
    render partial: "integration_connections/mapping", locals: tab_locals
  end

  # H5 — computed, shown with ticks, saved only by Confirm
  def suggest
    authorize @connection, :update?
    suggestions = IntegrationAccountMapping.suggest(@connection)
    respond(suggestions.any? ? "#{suggestions.size} suggested. Untick any that are wrong and confirm." : "Nothing to suggest.", suggestions:)
  end

  def confirm
    authorize @connection, :update?
    raw = params[:pairs]
    # pairs[0][mapping_id], pairs[0][kpi_mapping_id] … (a hash by index); two plain ids, checked by the model
    list = raw.is_a?(ActionController::Parameters) ? raw.values : Array(raw)
    pairs = list.first(BATCH).each_with_object({}) do |pair, out|
      next unless pair.respond_to?(:[]) && pair[:kpi_mapping_id].present?

      out[pair[:mapping_id].to_i] = pair[:kpi_mapping_id].to_i
    end
    count = IntegrationAccountMapping.confirm!(@connection, pairs)
    respond(if count.positive?
              "#{count} #{count == 1 ? 'account' : 'accounts'} mapped"
            else
              "Nothing was mapped."
            end, level: count.positive? ? :notice : :alert)
  end

  # E5 — one account: a KPI, Ignore, or Not mapped
  def update
    authorize @connection, :update?
    row = IntegrationAccountMapping.where(integration_connection_id: @connection.id).find(params[:id])
    value = params[:target].to_s
    if value.in?(%w[ignored unmapped])
      row.set!(value)
    else
      row.set!("mapped", value.to_i)
    end
    respond("#{row.label} #{{ 'ignored' => 'ignored', 'unmapped' => 'set to Not mapped' }.fetch(value, 'mapped')}")
  rescue ActiveRecord::RecordInvalid => e
    respond(e.record.errors.full_messages.to_sentence, level: :alert)
  end

  # E7
  def standard_kpis
    authorize @connection, :update?
    added = IntegrationAccountMapping.add_standard_kpis!(@connection)
    respond(added.any? ? "Added #{added.to_sentence}." : "#{@connection.owner.try(:investor_name)} already has the standard KPIs.")
  rescue ActiveRecord::RecordInvalid => e
    respond(e.record.errors.full_messages.to_sentence, level: :alert)
  end

  private

  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:integration_connection_id])
  end

  def tab_locals(suggestions: [])
    status = params[:status].presence_in(IntegrationAccountMapping::STATUSES) || "all"
    all = IntegrationAccountMapping.where(integration_connection_id: @connection.id)
    counts = all.group(:status).count
    rows = (status == "all" ? all : all.where(status:)).order(:code, :name).limit(BATCH).to_a
    kpis = IntegrationAccountMapping.kpi_mappings_of(@connection).order(:position).pluck(:id, :standard_kpi_name, :reported_kpi_name)
                                    .map { |id, standard, reported| [standard.presence || reported, id] }
    have = kpis.to_set { |name, _| name.to_s.downcase }
    missing_standard = IntegrationAccountMapping::STANDARD_KPIS.map(&:first).reject { |name| have.include?(name.downcase) }
    { connection: @connection, rows:, kpis:, counts:, status:, suggestions:, missing_standard:, conn_policy: policy(@connection),
      message: nil, level: :notice }
  end

  def respond(message, level: :notice, **locals)
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace(FRAME, partial: "integration_connections/mapping", locals: tab_locals(**locals)), message, level)
      end
      format.html { render partial: "integration_connections/mapping", locals: tab_locals(**locals).merge(message:, level:) }
    end
  end
end
