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

  def self.kpi_mappings_of(connection)
    InvestorKpiMapping.unscope(:order).where(entity_id: connection.entity_id, investor_id: connection.owner_id)
  end

  private

  # X6 — a target must be one of this connection's company's KPI mappings; xero-fund-ledger-sync X3 — or one of
  # the connection's fund's ledger accounts
  def target_of_the_company
    return if target_id.blank?

    owner_id = integration_connection&.owner_id
    if integration_connection&.owner_type == "Fund"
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
end
