# One account in another system (a Xero account) and the CapHive target it feeds — today a portfolio
# company's KPI mapping (xero-connector card ⑤, D6). Several accounts can feed one KPI (their amounts are
# added); an account can be ignored. Rows are written by the fetch (accounts seen) and by the admin
# (suggest + confirm, or one row at a time). Worked examples H5, H6, E5–E7, X6, X7.
class IntegrationAccountMapping < ApplicationRecord
  STATUSES = %w[unmapped mapped ignored].freeze

  # Xero account type → the standard KPI it suggests (design ⑤); other systems' own come from their connector
  # (IntegrationProvider#account_suggestions — accounting-connectors ①)
  SUGGESTIONS = {
    "REVENUE" => "Revenue", "SALES" => "Revenue", "OTHERINCOME" => "Revenue",
    "DIRECTCOSTS" => "COGS",
    "EXPENSE" => "Operating expenses", "OVERHEADS" => "Operating expenses", "DEPRECIATN" => "Operating expenses",
    "BANK" => "Cash"
  }.freeze

  # E7 — what "Add standard KPIs" creates on a company that lacks them: [name, category, formula]
  STANDARD_KPIS = [
    ["Revenue", "Income Statement", nil], ["COGS", "Income Statement", nil],
    ["Gross profit", "Income Statement", "Revenue - COGS"], ["Operating expenses", "Income Statement", nil],
    ["Net profit", "Income Statement", "Revenue - COGS - Operating expenses"], ["Cash", "Balance Sheet", nil]
  ].freeze

  BALANCE_TYPES = %w[BANK].freeze
  # xero-fund-ledger-sync D4 — which side is the record: "in" from the other system, "out" to it
  DIRECTIONS = { "in" => "From Xero", "out" => "To Xero" }.freeze
  # Xero account types reported on the balance sheet (a month's figure is the month-end balance)
  BALANCE_SHEET_TYPES = %w[BANK CURRENT FIXED CURRLIAB TERMLIAB EQUITY].freeze

  Suggestion = Data.define(:mapping_id, :account, :kpi_mapping_id, :kpi_name)

  belongs_to :entity
  belongs_to :integration_connection
  belongs_to :target, polymorphic: true, optional: true

  attr_readonly :entity_id, :integration_connection_id, :external_id

  validates :external_id, presence: true, length: { maximum: 64 }
  validates :status, inclusion: { in: STATUSES }
  validates :target, presence: true, if: -> { status == "mapped" }
  validates :direction, inclusion: { in: DIRECTIONS.keys }, allow_nil: true
  validate :target_of_the_company
  validate :ledger_rules, if: -> { target_type == "FinancialStatementAccount" }
  validate :statement_rule_rules, if: -> { target_type == "FinancialStatementMappingRule" }

  scope :mapped, -> { where(status: "mapped") }
  scope :inbound, -> { mapped.where(direction: "in") }
  scope :outbound, -> { mapped.where(direction: "out") }

  def label = [code, name].compact_blank.join(" ")
  def balance? = BALANCE_TYPES.include?(account_type)

  # The fetch saw these accounts (Xero's Accounts list), with the latest month's amounts.
  # New accounts arrive Not mapped (E6); known ones keep their mapping and get fresh names/amounts.
  # @param accounts [Array<Hash>] Xero Account JSON — other systems' accounts are put in the same shape by their
  #   connector (AccountID, Code, Name, Type, Class; accounting-connectors ①)
  # @param latest [Hash{String => BigDecimal}] AccountID → the latest month's amount
  # @return [Integer] accounts seen
  def self.upsert_seen!(connection, accounts, latest: {}, period: nil)
    existing = where(integration_connection_id: connection.id).index_by(&:external_id)
    now = Time.current
    fresh = []
    accounts.each do |account|
      id = account["AccountID"].to_s.first(64)
      next if id.blank?

      attrs = { code: account["Code"].to_s.first(20).presence, name: account["Name"].to_s.first(150), account_type: account["Type"].to_s.first(30),
                account_class: account["Class"].to_s.first(20), latest_amount: latest[id], latest_period: (period if latest.key?(id)) }
      if (row = existing[id])
        row.assign_attributes(attrs)
        row.update_columns(attrs.merge(updated_at: now)) if row.changed?
      else
        fresh << attrs.merge(entity_id: connection.entity_id, integration_connection_id: connection.id, external_id: id, status: "unmapped",
                             created_at: now, updated_at: now)
      end
    end
    insert_all(fresh) if fresh.any?
    accounts.size
  end

  # H5 — Not mapped accounts whose type suggests a KPI the company has (by standard or reported name)
  # @return [Array<Suggestion>]
  def self.suggest(connection)
    kpis = kpi_mappings_of(connection).pluck(:id, :standard_kpi_name, :reported_kpi_name)
    by_name = kpis.each_with_object({}) do |(id, standard, reported), out|
      [standard, reported].compact.each { |n| out[n.to_s.strip.downcase] ||= [id, standard.presence || reported] }
    end
    suggestions = connection.connector.account_suggestions
    where(integration_connection_id: connection.id, status: "unmapped").order(:code, :name).filter_map do |row|
      kpi_id, kpi_name = by_name[suggestions[row.account_type].to_s.downcase]
      Suggestion.new(row.id, row.label, kpi_id, kpi_name) if kpi_id
    end
  end

  # H5, X6 — { mapping id => KPI mapping id }; only this connection's rows and this company's KPIs
  # @return [Integer] how many were mapped
  def self.confirm!(connection, pairs)
    allowed = kpi_mappings_of(connection).where(id: pairs.values).pluck(:id).to_set
    ids = where(integration_connection_id: connection.id, id: pairs.keys).pluck(:id).to_set
    accepted = pairs.select { |mapping_id, kpi_id| ids.include?(mapping_id) && allowed.include?(kpi_id) }
    now = Time.current
    # Checked above in two queries (this connection's rows, this company's KPIs), so written without
    # re-validating each row — one update per KPI, not per account
    accepted.group_by { |_mapping_id, kpi_id| kpi_id }.each do |kpi_id, group|
      where(id: group.map(&:first)).update_all(status: "mapped", target_type: "InvestorKpiMapping", target_id: kpi_id, updated_at: now)
    end
    accepted.size
  end

  # E5 / one row: map to a KPI, ignore, or set back to Not mapped
  def set!(status, kpi_id = nil)
    case status
    when "mapped" then update!(status:, target_type: "InvestorKpiMapping", target_id: kpi_id)
    when "ignored", "unmapped" then update!(status:, target_type: nil, target_id: nil, direction: nil)
    else raise ArgumentError, "unknown status"
    end
  end

  # xero-fund-ledger-sync H2, X1–X3 — one account to a ledger account of the fund, with a direction
  def set_ledger!(account_id, direction)
    update!(status: "mapped", target_type: "FinancialStatementAccount", target_id: account_id, direction:)
  end

  # xero-statements-funds D3 — one account to a mapping rule of a statements-only fund, with a direction
  def set_rule!(rule_id, direction)
    update!(status: "mapped", target_type: "FinancialStatementMappingRule", target_id: rule_id, direction:)
  end

  # The Mapping tab's choice for a fund's connection: a rule in statements mode, a ledger account otherwise
  def set_books_target!(target_id, direction)
    XeroLedgerProvider.statements_books?(integration_connection) ? set_rule!(target_id, direction) : set_ledger!(target_id, direction)
  end

  # A balance-sheet account's monthly figure is its month-end balance (movement = change); P&L: the month's amount
  def balance_sheet? = BALANCE_SHEET_TYPES.include?(account_type)

  # E7 — the standard KPIs the company lacks, created through the existing model (its own validations)
  # @return [Array<String>] the names added
  def self.add_standard_kpis!(connection)
    company = connection.owner
    have = kpi_mappings_of(connection).pluck(:standard_kpi_name, :reported_kpi_name).flatten.compact.to_set(&:downcase)
    STANDARD_KPIS.filter_map do |name, category, formula|
      next if have.include?(name.downcase)

      InvestorKpiMapping.create!(entity_id: company.entity_id, investor: company, reported_kpi_name: name, standard_kpi_name: name, category:,
                                 data_type: "numeric", show_in_report: true, autofill: (formula ? "compute" : nil), compute_formula: formula)
      name
    end
  end

  # H6 — the month totals of each mapped KPI: accounts mapped to the same KPI are added; a mapped account
  # with no amount counts as 0 (design ⑥)
  # @param totals [Hash{AccountID => Hash{Date => BigDecimal}}]
  # @return [Hash{Date => Hash{kpi_mapping_id => BigDecimal}}]
  def self.kpi_totals(connection, totals, months)
    mapped.where(integration_connection_id: connection.id, target_type: "InvestorKpiMapping")
          .pluck(:external_id, :target_id).each_with_object(months.index_with { {} }) do |(account, kpi_id), out|
      months.each do |month|
        out[month][kpi_id] = (out[month][kpi_id] || BigDecimal(0)) + (totals.dig(account, month) || BigDecimal(0))
      end
    end
  end

  # integration-portfolio-scale H1–H3, E1–E3 — fill this connection's Not mapped accounts from another
  # connection of the same system in the same entity: accounts are paired by code (by name when either has
  # no code); a KPI target is paired by its name on this company, a ledger target by its name in this fund.
  # Rows already mapped or ignored here are never changed. Targets go through the model's own checks.
  # @return [Hash] copied: Integer, skipped: Array<String> (labels whose target has no counterpart here)
  def self.copy_from!(connection, source)
    raise ArgumentError, "not a sibling connection" unless copy_sources(connection).exists?(id: source.id)

    source_rows = where(integration_connection_id: source.id, status: %w[mapped ignored]).to_a
    by_code = source_rows.select { |r| r.code.present? }.index_by(&:code)
    by_name = source_rows.index_by { |r| r.name.to_s.strip.downcase }
    targets = copy_targets(connection, source, source_rows)
    copied = 0
    skipped = []
    transaction do
      where(integration_connection_id: connection.id, status: "unmapped").order(:code, :name).find_each do |row|
        from = (row.code.present? && by_code[row.code]) || by_name[row.name.to_s.strip.downcase]
        next unless from

        if from.status == "ignored"
          row.set!("ignored")
        elsif (target_id = targets[[from.target_type, from.target_id]])
          row.update!(status: "mapped", target_type: from.target_type, target_id:, direction: from.direction)
        else
          next skipped << row.label
        end
        copied += 1
      rescue ActiveRecord::RecordInvalid
        skipped << row.label
      end
      copy_clearing!(connection, source) if connection.owner_type == "Fund"
    end
    { copied:, skipped: }
  end

  # The other connections a mapping can be copied from: same entity, same system, still connected, with a mapping
  def self.copy_sources(connection)
    sources = IntegrationConnection.not_disconnected.where(entity_id: connection.entity_id, provider: connection.provider)
                                   .where.not(id: connection.id)
                                   .where(id: mapped.or(where(status: "ignored")).select(:integration_connection_id))
    return sources unless connection.owner_type == "Fund"

    # xero-statements-funds D11 — a fund's mapping copies only between connections of the same mode (ledger
    # accounts and mapping rules don't pair); a firm has a handful of fund connections, so read here
    statements = XeroLedgerProvider.statements_books?(connection)
    sources.where(id: sources.select { |c| XeroLedgerProvider.statements_books?(c) == statements }.map(&:id))
  end

  # { [target_type, source target id] => this connection's target id } — paired by name
  def self.copy_targets(connection, source, source_rows)
    kpi_ids = source_rows.select { |r| r.target_type == "InvestorKpiMapping" }.map(&:target_id)
    ledger_ids = source_rows.select { |r| r.target_type == "FinancialStatementAccount" }.map(&:target_id)
    out = {}
    if kpi_ids.any?
      mine = kpi_mappings_of(connection).pluck(:id, :standard_kpi_name, :reported_kpi_name)
                                        .each_with_object({}) { |(id, s, r), h| [s, r].compact.each { |n| h[n.strip.downcase] ||= id } }
      kpi_mappings_of(source).where(id: kpi_ids).pluck(:id, :standard_kpi_name, :reported_kpi_name).each do |id, s, r|
        match = [s, r].compact.lazy.map { |n| mine[n.strip.downcase] }.find(&:itself)
        out[["InvestorKpiMapping", id]] = match if match
      end
    end
    if ledger_ids.any?
      mine = FinancialStatementAccount.where(fund_id: connection.owner_id).pluck(:name, :id).to_h { |n, id| [n.to_s.strip.downcase, id] }
      FinancialStatementAccount.where(id: ledger_ids, fund_id: source.owner_id).pluck(:id, :name).each do |id, name|
        out[["FinancialStatementAccount", id]] = mine[name.to_s.strip.downcase] if mine[name.to_s.strip.downcase]
      end
    end
    rule_ids = source_rows.select { |r| r.target_type == "FinancialStatementMappingRule" }.map(&:target_id)
    out.merge!(copy_rule_targets(connection.owner_id, source.owner_id, rule_ids)) if rule_ids.any?
    out
  end

  # xero-statements-funds D11 — { ["FinancialStatementMappingRule", source rule id] => this fund's rule id }, paired by
  # entry type and name (case and spaces ignored)
  def self.copy_rule_targets(fund_id, source_fund_id, rule_ids)
    key = ->(type, name) { [type.to_s.strip.downcase, name.to_s.strip.downcase] }
    mine = FinancialStatementMappingRule.where(fund_id:, excluded: false).pluck(:entry_type, :name, :id).to_h { |t, n, id| [key.call(t, n), id] }
    FinancialStatementMappingRule.where(id: rule_ids, fund_id: source_fund_id).pluck(:id, :entry_type, :name).each_with_object({}) do |(id, type, name), out|
      match = mine[key.call(type, name)]
      out[["FinancialStatementMappingRule", id]] = match if match
    end
  end
  private_class_method :copy_rule_targets
  private_class_method :copy_targets

  # A fund's clearing accounts, when this connection has none yet (the Xero code as is; the ledger account by name)
  def self.copy_clearing!(connection, source)
    mine = connection.settings_hash
    theirs = source.settings_hash
    add = {}
    add["xero_clearing_code"] = theirs["xero_clearing_code"] if mine["xero_clearing_code"].blank? && theirs["xero_clearing_code"].present?
    if mine["clearing_account_id"].blank? && theirs["clearing_account_id"].present?
      name = FinancialStatementAccount.where(id: theirs["clearing_account_id"], fund_id: source.owner_id).pick(:name)
      add["clearing_account_id"] = FinancialStatementAccount.where(fund_id: connection.owner_id, name:).pick(:id) if name
    end
    # xero-statements-funds D5 — a statements fund's balancing rule, paired by entry type and name
    add["clearing_rule_id"] = copy_rule_targets(connection.owner_id, source.owner_id, [theirs["clearing_rule_id"]]).values.first if mine["clearing_rule_id"].blank? && theirs["clearing_rule_id"].present?
    add.compact!
    rows = mapped.where(integration_connection_id: connection.id)
    add.delete("xero_clearing_code") if add["xero_clearing_code"] && rows.exists?(code: add["xero_clearing_code"])
    add.delete("clearing_account_id") if add["clearing_account_id"] && rows.exists?(target_type: "FinancialStatementAccount",
                                                                                    target_id: add["clearing_account_id"])
    add.delete("clearing_rule_id") if add["clearing_rule_id"] && rows.exists?(target_type: "FinancialStatementMappingRule",
                                                                              target_id: add["clearing_rule_id"])
    connection.update!(settings: mine.merge(add)) if add.any?
  end
  private_class_method :copy_clearing!

  def self.kpi_mappings_of(connection)
    InvestorKpiMapping.unscope(:order).where(entity_id: connection.entity_id, investor_id: connection.owner_id)
  end

  private

  # X6 — a target must be one of this connection's company's KPI mappings; xero-fund-ledger-sync X3 — or one of
  # the connection's fund's ledger accounts
  def target_of_the_company
    return if target_id.blank?

    owner_id = integration_connection&.owner_id
    if integration_connection&.owner_type == "Fund" && XeroLedgerProvider.statements_books?(integration_connection)
      # xero-statements-funds X3 — a statements connection maps to the fund's own rules that send entries to an account
      ok = target_type == "FinancialStatementMappingRule" &&
           FinancialStatementMappingRule.where(excluded: false).where.not(financial_statement_account_id: nil)
                                        .exists?(id: target_id, entity_id:, fund_id: owner_id)
      errors.add(:target, "must be one of this fund's mapping rules that sends entries to a statement account") unless ok
    elsif integration_connection&.owner_type == "Fund"
      ok = target_type == "FinancialStatementAccount" && FinancialStatementAccount.exists?(id: target_id, entity_id:, fund_id: owner_id)
      errors.add(:target, "must be one of this fund's ledger accounts") unless ok
    else
      ok = target_type == "InvestorKpiMapping" &&
           InvestorKpiMapping.unscope(:order).exists?(id: target_id, entity_id:, investor_id: owner_id)
      errors.add(:target, "must be a KPI of this company") unless ok
    end
  end

  # X1, X2 — a direction; one ledger account never both ways on a connection; neither clearing account mapped
  def ledger_rules
    return errors.add(:direction, "must be From Xero or To Xero") if direction.blank?

    settings = integration_connection.settings_hash
    errors.add(:base, "#{code} is the Xero clearing account; it can't be mapped") if code.present? && code == settings["xero_clearing_code"]
    errors.add(:base, "That ledger account is the clearing account; it can't be mapped") if target_id.to_i == settings["clearing_account_id"].to_i
    other = self.class.mapped.where(integration_connection_id:, target_type: "FinancialStatementAccount", target_id:)
                .where.not(id:).where.not(direction:).exists?
    return unless other

    name = FinancialStatementAccount.where(id: target_id).pick(:name)
    errors.add(:base, direction == "out" ? "#{name} already receives from Xero on this connection" : "#{name} already goes to Xero on this connection")
  end

  # xero-statements-funds X1, X2 — a direction; one rule never both ways on a connection; the balancing rule and the
  # Xero clearing account never mapped. Several Xero accounts may feed one rule From Xero (their amounts add up).
  def statement_rule_rules
    return errors.add(:direction, "must be From Xero or To Xero") if direction.blank?

    settings = integration_connection.settings_hash
    errors.add(:base, "#{code} is the Xero clearing account; it can't be mapped") if code.present? && code == settings["xero_clearing_code"]
    errors.add(:base, "That rule is the balancing rule; it can't be mapped") if target_id.to_i == settings["clearing_rule_id"].to_i
    other = self.class.mapped.where(integration_connection_id:, target_type: "FinancialStatementMappingRule", target_id:)
                .where.not(id:).where.not(direction:).exists?
    return unless other

    label = FinancialStatementMappingRule.find_by(id: target_id)&.key_label
    errors.add(:base, direction == "out" ? "#{label} already receives from Xero on this connection" : "#{label} already goes to Xero on this connection")
  end
end
