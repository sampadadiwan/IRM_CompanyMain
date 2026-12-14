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
    render partial: partial_name, locals: tab_locals
  end

  # xero-fund-ledger-sync ③ — the two accounts that balance each month's journal (neither may be mapped)
  def clearing
    authorize @connection, :update?
    return statements_clearing if statements_books?

    account_id = params[:clearing_account_id].presence&.to_i
    code = params[:xero_clearing_code].presence&.to_s&.first(20)
    rows = IntegrationAccountMapping.mapped.where(integration_connection_id: @connection.id)
    error = if account_id && !FinancialStatementAccount.exists?(id: account_id, fund_id: @connection.owner_id)
              "That isn't one of #{@connection.owner.name}'s ledger accounts"
            elsif account_id && rows.exists?(target_type: "FinancialStatementAccount", target_id: account_id)
              "That ledger account is mapped; choose an account no Xero account feeds"
            elsif code && rows.exists?(code:)
              "#{code} is mapped; set it to Not mapped first"
            end
    return respond(error, level: :alert) if error

    @connection.update!(settings: @connection.settings_hash.merge("clearing_account_id" => account_id, "xero_clearing_code" => code))
    respond("Clearing accounts saved")
  end

  # integration-portfolio-scale H1 — fill Not mapped accounts from a sibling connection's mapping
  def copy
    authorize @connection, :update?
    source = IntegrationAccountMapping.copy_sources(@connection).merge(policy_scope(IntegrationConnection)).find_by(id: params[:source_id])
    return respond("Choose a connection to copy from", level: :alert) unless source

    result = IntegrationAccountMapping.copy_from!(@connection, source)
    message = if result[:copied].zero? && result[:skipped].empty?
                "Nothing to copy: no Not mapped account here has a counterpart in #{source.name}"
              else
                "#{result[:copied]} #{result[:copied] == 1 ? 'account' : 'accounts'} copied from #{source.name}"
              end
    if result[:skipped].any?
      target = if statements_books? then "mapping rule"
               elsif @connection.owner_type == "Fund" then "ledger account"
               else "KPI"
               end
      message += ". Not copied (no matching #{target} here): " \
                 "#{result[:skipped].first(5).to_sentence}#{" and #{result[:skipped].size - 5} more" if result[:skipped].size > 5}"
    end
    respond(message, level: result[:copied].positive? ? :notice : :alert)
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
    elsif @connection.connector.try(:maps_ledger?)
      direction, target_id = value.split(":", 2)
      # a ledger account, or a mapping rule for a statements-only fund (xero-statements-funds D3)
      row.set_books_target!(target_id.to_i, direction)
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

  def partial_name
    return "integration_connections/statements_mapping" if statements_books?

    @connection.connector.try(:maps_ledger?) ? "integration_connections/ledger_mapping" : "integration_connections/mapping"
  end

  # xero-statements-funds D1 — a fund's Xero connected while its ledger was off: targets are mapping rules
  def statements_books?
    @connection.owner_type == "Fund" && XeroLedgerProvider.statements_books?(@connection)
  end

  # xero-statements-funds D5 — the optional balancing rule (CapHive) and the Xero clearing account (neither mapped)
  def statements_clearing
    rule_id = params[:clearing_rule_id].presence&.to_i
    code = params[:xero_clearing_code].presence&.to_s&.first(20)
    rows = IntegrationAccountMapping.mapped.where(integration_connection_id: @connection.id)
    error = if rule_id && !FinancialStatementMappingRule.where(excluded: false).exists?(id: rule_id, fund_id: @connection.owner_id)
              "That isn't one of #{@connection.owner.name}'s mapping rules"
            elsif rule_id && rows.exists?(target_type: "FinancialStatementMappingRule", target_id: rule_id)
              "That rule is mapped; choose a rule no Xero account feeds"
            elsif code && rows.exists?(code:)
              "#{code} is mapped; set it to Not mapped first"
            end
    return respond(error, level: :alert) if error

    @connection.update!(settings: @connection.settings_hash.merge("clearing_rule_id" => rule_id, "xero_clearing_code" => code))
    respond("Clearing accounts saved")
  end

  def tab_locals(suggestions: [])
    status = params[:status].presence_in(IntegrationAccountMapping::STATUSES) || "all"
    all = IntegrationAccountMapping.where(integration_connection_id: @connection.id)
    counts = all.group(:status).count
    rows = (status == "all" ? all : all.where(status:)).order(:code, :name).limit(BATCH).to_a
    return ledger_locals(all, counts, rows, status) if @connection.connector.try(:maps_ledger?)

    kpis = IntegrationAccountMapping.kpi_mappings_of(@connection).order(:position).pluck(:id, :standard_kpi_name, :reported_kpi_name)
                                    .map { |id, standard, reported| [standard.presence || reported, id] }
    have = kpis.to_set { |name, _| name.to_s.downcase }
    missing_standard = IntegrationAccountMapping::STANDARD_KPIS.map(&:first).reject { |name| have.include?(name.downcase) }
    { connection: @connection, rows:, kpis:, counts:, status:, suggestions:, missing_standard:, conn_policy: policy(@connection),
      message: nil, level: :notice, copy_sources: copy_sources }
  end

  def ledger_locals(all, counts, rows, status)
    locals = { connection: @connection, rows:, all_rows: all.order(:code).limit(BATCH).to_a, counts:, status:,
               directions: all.mapped.group(:direction).count, conn_policy: policy(@connection), message: nil, level: :notice,
               ledger_accounts: FinancialStatementAccount.where(fund_id: @connection.owner_id).order(:name).to_a, copy_sources: }
    return locals unless statements_books?

    # Rules that send entries to an account (Excluded rules feed nothing), with their account for the label
    locals.merge(rules: FinancialStatementMappingRule.where(fund_id: @connection.owner_id, excluded: false).where.not(financial_statement_account_id: nil)
                                                     .includes(:account).order(:entry_type, :name).to_a,
                 mismatch: XeroLedgerProvider.books_mismatch?(@connection))
  end

  def copy_sources
    return [] unless policy(@connection).update?

    IntegrationAccountMapping.copy_sources(@connection).merge(policy_scope(IntegrationConnection)).order(:name).pluck(:name, :id)
  end

  def respond(message, level: :notice, **locals)
    respond_to do |format|
      format.turbo_stream do
        render_streams(turbo_stream.replace(FRAME, partial: partial_name, locals: tab_locals(**locals)), message, level)
      end
      format.html { render partial: partial_name, locals: tab_locals(**locals).merge(message:, level:) }
    end
  end
end
