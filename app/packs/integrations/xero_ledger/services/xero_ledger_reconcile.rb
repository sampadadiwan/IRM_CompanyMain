# ④ Reconcile (xero-fund-ledger-sync D12, H5): for the last closed months, each mapped account's figure on both
# sides and the difference. From Xero accounts: Xero's movement vs what CapHive's approved Xero journals booked.
# To Xero accounts: CapHive's ledger movement vs what CapHive's manual journals posted in Xero. Read only (a few
# Xero calls); differences that are still waiting (a journal not yet approved, a month not yet posted) show as such.
class XeroLedgerReconcile
  Row = Data.define(:month, :direction, :code, :label, :ledger_account, :caphive, :xero) do
    def difference = (caphive - xero).round(2)
    def settled? = difference.abs < BigDecimal("0.01")
  end

  def initialize(connection)
    @connection = connection
    @provider = connection.connector
  end

  def call
    # xero-statements-funds D12 — a fund connected without the ledger reconciles its mapping rules
    return XeroStatementsReconcile.new(@connection).call if XeroLedgerProvider.statements_books?(@connection)

    months = @provider.months_for(@connection).last(XeroLedgerProvider::NIGHTLY_MONTHS)
    return [] if months.empty?

    api = @provider.client(@connection)
    mappings = IntegrationAccountMapping.mapped.where(integration_connection_id: @connection.id).where.not(direction: nil).order(:code).to_a
    names = FinancialStatementAccount.where(id: mappings.map(&:target_id)).pluck(:id, :name).to_h
    inbound(api, mappings.select { |m| m.direction == "in" }, months, names) + outbound(api, mappings.select { |m| m.direction == "out" }, months, names)
  end

  private

  def inbound(api, mappings, months, names)
    return [] if mappings.empty?

    figures = XeroLedgerInbound.new(@connection, api, nil).send(:monthly_figures, mappings, months)
    months.flat_map do |month|
      booked = booked_lines(month)
      mappings.map do |m|
        Row.new(month:, direction: "in", code: m.code, label: m.label, ledger_account: names[m.target_id],
                caphive: booked.fetch(m.target_id, 0.to_d) / 100, xero: figures.dig(m.external_id, month).to_d)
      end
    end
  end

  # What CapHive's approved Xero journals (and corrections) booked per ledger account for the month
  def booked_lines(month)
    ref = XeroLedgerInbound.ref(@connection, month)
    FundLedgerJournalLine.joins(:journal).where(fund_ledger_journals: { fund_id: @connection.owner_id, status: "approved" })
                         .where("fund_ledger_journals.import_ref = ? OR fund_ledger_journals.import_ref LIKE ?", ref, "#{ref}-C%")
                         .group(:financial_statement_account_id).sum(:amount_cents).transform_values(&:to_d)
  end

  def outbound(api, mappings, months, names)
    return [] if mappings.empty?

    out = XeroLedgerOutbound.new(@connection, api, nil)
    codes = mappings.to_h { |m| [m.code, m.target_id] }
    months.flat_map do |month|
      wanted = out.wanted(month, codes)
      posted = out.posted(month)
      mappings.map do |m|
        Row.new(month:, direction: "out", code: m.code, label: m.label, ledger_account: names[m.target_id],
                caphive: wanted.fetch(m.code, 0.to_d).round(2), xero: posted.fetch(m.code, 0.to_d).round(2))
      end
    end
  end
end
