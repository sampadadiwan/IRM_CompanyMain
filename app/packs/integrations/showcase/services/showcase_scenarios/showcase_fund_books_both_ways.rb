# Showcase scenario (xero-fund-ledger-sync H6, D13): Showcase Fund I's books both ways with a simulated Xero.
# Xero's fees and interest come in as one ledger journal a month waiting for approval; CapHive's capital is posted
# to Xero as one manual journal a month; Reconcile agrees for the To Xero side. Provider, client, ledger journal
# actions and the pass job all run for real; only Xero is simulated.
class ShowcaseFundBooksBothWays < IntegrationShowcaseScenario
  scenario key: "fund_books_both_ways", title: "Fund books both ways (Xero)", milestone: "Xero ledger",
           description: "Fees and interest from Xero become ledger journals; CapHive's capital goes to Xero.", vendor: "Xero"

  step "Connect a simulated Xero to Showcase Fund I's ledger", side: "caphive", method_name: :connect
  step "Map: fees and interest From Xero, capital To Xero", side: "caphive", method_name: :map
  step "The nightly sync runs", side: "caphive", method_name: :sync
  step "Last month's fees wait for approval as a ledger journal", side: "caphive", method_name: :inbound_journal
  step "Xero holds CapHive's capital as manual journals", side: "vendor", method_name: :manual_journals
  step "Reconcile: Xero agrees with CapHive's capital", side: "vendor", method_name: :reconcile

  def ready_checks
    super + [{ ok: fund_ledger_on?, label: "Showcase Fund I's ledger is on (Financial statements › Ledger; Prepare again outside production)",
               fix: :prepare }]
  end

  def connect
    connection = showcase_connection || IntegrationSimulation.new(execute: true, out: StringIO.new, actor: user)
                                                             .connect("xero_ledger", entity.id, owner_id: fund.id).connection
    ctx["connection_id"] = connection.id
    IntegrationPassJob.perform_now(connection.id, "manual", user&.id) # Xero's chart of accounts
    Result.of(caphive: "#{connection.name} · #{connection.status}",
              links: [{ "label" => "Open connection", "path" => url_helpers.integration_connection_path(connection, tab: "mapping") }])
  end

  def map
    clearing = FinancialStatementAccount.find_or_create_by!(fund_id: fund.id, name: "Xero clearing") do |a|
      a.entity_id = fund.entity_id
      a.account_type = "liability"
    end
    connection.update!(settings: connection.settings_hash.merge("clearing_account_id" => clearing.id, "xero_clearing_code" => "899"))
    plan = { "404" => [account_like("expense", /audit|professional/i), "in"], "270" => [account_like("income", /interest/i), "in"],
             "300" => [contributions_account, "out"] }
    plan.each do |code, (account, direction)|
      check!(account.present?, expected: "a #{direction == 'in' ? 'fee/interest' : 'capital'} account in Showcase Fund I for #{code}", got: "none")
      row = IntegrationAccountMapping.find_by!(integration_connection_id: connection.id, code:)
      row.set_ledger!(account.id, direction) unless row.status == "mapped" && row.target_id == account.id && row.direction == direction
    end
    Result.of(caphive: "404, 270 From Xero; 300 To Xero; clearing: Xero clearing / 899")
  end

  def sync
    IntegrationPassJob.perform_now(connection.id, "manual", user&.id)
    run = connection.integration_sync_runs.where(kind: "pass").order(:id).last
    check!(run&.status == "succeeded", expected: "the sync completes", got: [run&.display_status, run&.error_message].compact.join(": "))
    Result.of(caphive: "Sync: #{run.written_count} written, #{run.skipped_count} unchanged")
  end

  def inbound_journal
    month = (Time.zone.today << 1).beginning_of_month
    journal = FundLedgerJournal.find_by(fund_id: fund.id, import_ref: XeroLedgerInbound.ref(connection, month))
    check!(journal.present?, expected: "a ledger journal for #{I18n.l(month, format: '%b %Y')}", got: "none")
    Result.of(caphive: "#{journal.description} · #{journal.status_label}",
              links: [{ "label" => "Open journal", "path" => url_helpers.fund_ledger_journal_path(journal, fund_id: fund.id) }])
  end

  def manual_journals
    journals = connection.integration_simulated_records.live.of_type("ManualJournal").order(:id).to_a
    check!(journals.any?, expected: "at least one manual journal in Xero", got: "none")
    Result.of(vendor: "#{journals.size} posted · latest: #{journals.last.fields['Narration']}",
              links: [{ "label" => "Open console", "path" => url_helpers.integration_simulator_console_path(connection) }])
  end

  def reconcile
    rows = XeroLedgerReconcile.new(connection).call.select { |row| row.direction == "out" }
    open = rows.reject(&:settled?)
    check!(open.empty?, expected: "no difference for capital", got: open.map { |r| "#{I18n.l(r.month, format: '%b %Y')} #{r.difference}" }.join(", "))
    Result.of(vendor: "Capital agrees for #{rows.map(&:month).uniq.size} months",
              links: [{ "label" => "Reconcile", "path" => url_helpers.integration_connection_path(connection, tab: "reconcile") }])
  end

  private

  def fund = showcase.fund

  def fund_ledger_on? = showcase&.fund.present? && FundLedgerSetting.find_by(fund_id: showcase.fund.id)&.active? == true

  def showcase_connection
    IntegrationConnection.where(entity_id: entity.id, provider: "xero_ledger", owner: fund).not_disconnected.order(:id).last
  end

  def connection = IntegrationConnection.find(ctx["connection_id"])

  def account_like(type, pattern)
    accounts = FinancialStatementAccount.where(fund_id: fund.id, account_type: type).order(:name).to_a
    accounts.find { |a| a.name.match?(pattern) } || accounts.first
  end

  def contributions_account
    id = FundLedgerSystemAccount.where(fund_id: fund.id, kind: "contributions").pick(:financial_statement_account_id)
    FinancialStatementAccount.find_by(id:) || account_like("capital", /contribut|capital/i)
  end
end
