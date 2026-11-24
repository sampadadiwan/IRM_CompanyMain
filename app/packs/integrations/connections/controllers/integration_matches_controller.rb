# Matches tab (salesforce-connector card ②): the firm's investors and the CRM Account each is matched
# to; Suggest (exact, unique names), Confirm, Pick Account (search), Unmatch, and whether the CapHive
# commitment object is installed. Viewing: matches?; every change: update? (X8). Searching and checking
# call the CRM, so they are POSTs (GETs are read-only).
class IntegrationMatchesController < ApplicationController
  include IntegrationStreamAlerts

  PAGE = 25
  FRAME = "integration_connection_matches".freeze

  before_action :set_connection
  after_action :verify_authorized

  def index
    authorize @connection, :matches?
    render partial: "integration_connections/matches", locals: tab_locals
  end

  # H3 — computed, shown with ticks, saved only by Confirm
  def suggest
    authorize @connection, :update?
    suggestions = IntegrationMatcher.suggest(@connection)
    message = suggestions.any? ? "#{IntegrationMatcher.summary(suggestions)}. Tick the ones that are right and confirm." : "Nothing to suggest."
    respond(message, suggestions:)
  rescue IntegrationProvider::Error => e
    respond(e.plain || "#{@connection.provider_label} didn't answer. Try again shortly.", level: :alert)
  end

  def confirm
    authorize @connection, :update?
    raw = params[:pairs]
    # The form posts pairs[0][…], pairs[1][…] (a hash by index); a direct request may post a list
    list = raw.is_a?(ActionController::Parameters) ? raw.values : Array(raw)
    pairs = list.first(IntegrationMatcher::BATCH).filter_map do |pair|
      # Two plain values, checked against the firm's investors and the connection's matches — never assigned to a model
      next unless pair.respond_to?(:[])

      [pair[:investor_id].to_i, pair[:account_id].to_s.first(64)] if pair[:account_id].present?
    end
    count, messages = IntegrationMatcher.confirm!(@connection, pairs)
    respond(([("#{count} #{count == 1 ? 'investor' : 'investors'} matched" if count.positive?)] + messages).compact.join(" "),
            level: messages.any? ? :alert : :notice)
  end

  # H4 — accounts by name for one investor (the results replace that row's picker)
  def search
    authorize @connection, :update?
    investor = investors.find(params[:investor_id])
    results = @connection.connector.search_accounts(@connection, params[:q].to_s)
    respond(results.any? ? nil : "No #{@connection.provider_label} #{@connection.connector.account_word} matches “#{params[:q].to_s.truncate(40)}”.",
            picking: { investor.id => results })
  rescue IntegrationProvider::Error => e
    respond(e.plain || "#{@connection.provider_label} didn't answer. Try again shortly.", level: :alert)
  end

  # H4, X5
  def pick
    authorize @connection, :update?
    investor = investors.find(params[:investor_id])
    message = IntegrationMatcher.link!(@connection, investor, params[:account_id].to_s)
    respond(message || "#{investor.investor_name} matched", level: message ? :alert : :notice)
  end

  # E10
  def destroy
    authorize @connection, :update?
    investor = investors.find(params[:id])
    IntegrationMatcher.unmatch!(@connection, investor.id)
    respond("#{investor.investor_name} unmatched. No further figures are sent for them.")
  end

  # X10 — whether the CapHive commitment object exists in the org
  def check_object
    authorize @connection, :update?
    installed = @connection.connector.object_installed?(@connection)
    respond(installed ? "The CapHive commitment object is installed." : "Install the CapHive commitment object in #{@connection.provider_label} first.",
            level: installed ? :notice : :alert)
  rescue IntegrationProvider::Error => e
    respond(e.plain || "#{@connection.provider_label} didn't answer. Try again shortly.", level: :alert)
  end

  private

  def set_connection
    @connection = policy_scope(IntegrationConnection).find(params[:integration_connection_id])
  end

  def investors = @connection.entity.investors

  def tab_locals(suggestions: [], picking: {})
    links = IntegrationMatcher.links(@connection)
    matched_ids = links.pluck(:local_id)
    status = params[:status].presence_in(%w[matched unmatched]) || "all"
    scope = investors.order(:investor_name)
    scope = scope.where(id: matched_ids) if status == "matched"
    scope = scope.where.not(id: matched_ids) if status == "unmatched"
    scope = scope.where("investor_name LIKE ?", "%#{Investor.sanitize_sql_like(params[:q].to_s.strip)}%") if params[:q].present? && picking.empty?
    page = [params[:page].to_i, 1].max
    rows = scope.offset((page - 1) * PAGE).limit(PAGE).pluck(:id, :investor_name)
    accounts = links.where(local_id: rows.map(&:first)).pluck(:local_id, :external_id).to_h
    { connection: @connection, rows:, accounts:, page:, status:, suggestions:, picking:, more: scope.offset(page * PAGE).exists?,
      matched_count: matched_ids.size, total: investors.count, conn_policy: policy(@connection), message: nil, level: :notice }
  end

  def respond(message, level: :notice, **locals)
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace(FRAME, partial: "integration_connections/matches", locals: tab_locals(**locals)), message, level)
      end
      # A frame request (or no JavaScript): the tab itself, with the message inside it
      format.html { render partial: "integration_connections/matches", locals: tab_locals(**locals).merge(message:, level:) }
    end
  end
end
