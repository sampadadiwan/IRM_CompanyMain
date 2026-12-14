# ④ Reconcile for a fund without the ledger (openspec/changes/xero-statements-funds D12, H6): for the last closed
# months, each mapped rule on both sides. From Xero: Xero's movement of the accounts mapped to the rule vs the
# account entries the sync wrote under it (in the statement account's natural sign). To Xero: the rule's monthly
# total in the statements vs what CapHive's manual journals posted to its Xero account. Read only.
class XeroStatementsReconcile
  def initialize(connection)
    @connection = connection
    @provider = connection.connector
  end

  def call
    months = @provider.months_for(@connection).last(XeroLedgerProvider::NIGHTLY_MONTHS)
    return [] if months.empty?

    api = @provider.client(@connection)
    mappings = IntegrationAccountMapping.mapped.where(integration_connection_id: @connection.id, target_type: "FinancialStatementMappingRule")
                                        .where.not(direction: nil).order(:code).to_a
    inbound(api, mappings.select { |m| m.direction == "in" }, months) + outbound(api, mappings.select { |m| m.direction == "out" }, months)
  end

  private

  def inbound(api, mappings, months)
    return [] if mappings.empty?

    service = XeroStatementsInbound.new(@connection, api, nil)
    rules = service.load_rules(mappings)
    mappings = mappings.select { |m| rules[m.target_id] }
    figures = service.send(:monthly_figures, mappings, months)
    months.flat_map do |month|
      booked = service.booked(month)
      mappings.group_by(&:target_id).map do |rule_id, group|
        rule = rules[rule_id]
        sign = rule.account.flip_sign ? -1 : 1
        keys = group.map { |m| XeroStatementsInbound.entry_key(m, rule) }.uniq
        XeroLedgerReconcile::Row.new(month:, direction: "in", code: group.filter_map(&:code).join(", "), label: group.map(&:label).join(", "),
                                     ledger_account: label(rule), caphive: (keys.sum { |k| booked.fetch(k, 0.to_d) } * sign / 100).round(2),
                                     xero: group.sum { |m| figures.dig(m.external_id, month).to_d }.round(2))
      end
    end
  end

  def outbound(api, mappings, months)
    return [] if mappings.empty?

    out = XeroStatementsOutbound.new(@connection, api, nil)
    codes = out.send(:outbound_codes)
    rules = FinancialStatementMappingRule.where(fund_id: @connection.owner_id, id: codes.values).includes(:account).index_by(&:id)
    months.flat_map do |month|
      wanted = out.wanted(month, codes)
      posted = out.posted(month)
      codes.map do |code, rule_id|
        mapping = mappings.find { |m| m.code == code }
        XeroLedgerReconcile::Row.new(month:, direction: "out", code:, label: mapping&.label || code, ledger_account: label(rules[rule_id]),
                                     caphive: wanted.fetch(code, 0.to_d).round(2), xero: posted.fetch(code, 0.to_d).round(2))
      end
    end
  end

  def label(rule)
    return "—" unless rule

    "#{rule.key_label} → #{rule.account&.name || 'Excluded'}"
  end
end
