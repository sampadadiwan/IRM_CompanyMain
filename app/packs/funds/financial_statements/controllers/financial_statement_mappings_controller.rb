# Accounts (fund-ledger-simplify K3; was the Mapping tab): the fund's accounts grouped as the statements print them, and —
# with view=rules — the Mapping rules (For review · Placed · Excluded), the checks and a live preview of every account for a
# chosen period. Computed on each request by the calculator; nothing is run or saved. The same page for every fund (D4);
# with the ledger on it adds what fills each account and each income / expense account's other side.
# Worked examples H4, H5, H6, H7, H8, E2, E3, E17, E22 — openspec/changes/fund-financial-statements/design.md#worked-examples
class FinancialStatementMappingsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_fund_from_params
  after_action :verify_authorized

  def index
    authorize FinancialStatementMappingRule.new(fund: @fund, entity_id: @fund.entity_id)
    # A fund that hasn't been set up starts on the Statements tab's set-up screen
    @setting = FinancialStatementSetting.find_by(fund_id: @fund.id)
    return redirect_to(financial_statements_path(fund_id: @fund.id)) unless @setting

    # The period the preview, Unmapped list and checks are computed for
    @period_start, @period_end = preview_period
    # One calculator call: figures, checks, unmapped and which rule took each entry
    @preview = FinancialStatementPreview.new(fund: @fund, start_date: @period_start, end_date: @period_end)
    @result = @preview.result
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id).ordered
    @rules = FinancialStatementMappingRule.where(fund_id: @fund.id).includes(:account).order(:entry_type, :name)
    # Per-rule "what did this rule pick up" column
    @rule_previews = rule_previews
    # Accounts (default) or Mapping rules (view=rules, with its For review / Placed / Excluded tab)
    @view = params[:view] == "rules" ? "rules" : "accounts"
    @rules_tab = if %w[review placed excluded].include?(params[:tab])
                   params[:tab]
                 else
                   (@result.unmapped.any? ? "review" : "placed")
                 end
    # The system job each account does (Bank, Fee payable…): its section and badge (one query; may exist with the ledger off)
    @kinds = FundLedgerSystemAccount.where(fund_id: @fund.id).pluck(:financial_statement_account_id, :kind).to_h
    # Fund ledger: each account's "other side" (settles against), shown beside the rules and accounts so an uploaded
    # entry's whole transaction reads on one screen (one query; nothing when the ledger is off)
    ledger_setting = FundLedgerSetting.find_by(fund_id: @fund.id)
    @ledger_on = ledger_setting&.active?
    # The bank statement balance entry the cash check reads (the 💡 story says so on the rule that excludes it)
    @bank_statement = ledger_setting&.bank_statement_configured? ? [ledger_setting.bank_statement_entry_type, ledger_setting.bank_statement_entry_name] : nil
    @settles = {}
    if @ledger_on
      @settles = FundLedgerAccountSetting.where(fund_id: @fund.id).where.not(settles_against_account_id: nil)
                                         .pluck(:financial_statement_account_id, :settles_against_account_id).to_h
      # Needs attention: income / expense accounts with no other side, and old rules that would count ledger figures twice
      @check = FundLedgerSwitchCheck.new(@fund, ledger_setting)
      @filled_by = filled_by
    end
    # The 💡 "How this rule works" story: which statements each account is placed on (one query)
    @placements = FinancialStatementLayoutRow.joins(:definition).where(fund_id: @fund.id, row_type: "account")
                                             .pluck(:financial_statement_account_id, Arel.sql("financial_statement_definitions.name"))
                                             .group_by(&:first).transform_values { |rows| rows.map(&:last).uniq }
    fund_breadcrumbs(@view == "rules" ? "Mapping rules" : "Accounts")
  end

  # GET /financial_statement_mappings/preview?fund_id=&period_start=&period_end=
  # The statements for a period, one tab each, with only the accounts that statement uses and the
  # entries feeding them. Opened in a new browser tab from the Mapping tab; nothing is run or saved.
  # Worked examples H2, H8 — openspec/changes/fund-financial-statements/design.md#worked-examples
  def preview
    authorize FinancialStatementMappingRule.new(fund: @fund, entity_id: @fund.entity_id), :index?
    return redirect_to(financial_statements_path(fund_id: @fund.id)) unless FinancialStatementSetting.exists?(fund_id: @fund.id)

    @period_start, @period_end = preview_period
    # One calculator call for every statement, its accounts and the checks
    @preview = FinancialStatementPreview.new(fund: @fund, start_date: @period_start, end_date: @period_end)
    @result = @preview.result
    @accounts = FinancialStatementAccount.where(fund_id: @fund.id).index_by(&:id)
    # Account ids placed on each statement, in layout order
    @accounts_by_definition = FinancialStatementLayoutRow.where(fund_id: @fund.id, row_type: "account").order(:position, :id)
                                                         .pluck(:financial_statement_definition_id, :financial_statement_account_id)
                                                         .group_by(&:first).transform_values { |pairs| pairs.map(&:last).uniq }
    # account id => [[entry_type, name, figures]] of the entries feeding it this period
    @entries_by_account = Hash.new { |h, k| h[k] = [] }
    @result.assignments.each do |(entry_type, name), rule|
      next if rule["excluded"]

      @entries_by_account[rule["account_key"]] << [entry_type, name, @result.pairs[[entry_type, name]]]
    end
    fund_breadcrumbs("Statements preview")
  end

  private

  # fund-ledger-simplify K3: account id => [[source, what exactly]] — the four places an account's figures come from, for the
  # Filled by icons. Small tables only (rules, settings, splits, journal lines); no account entries are read.
  def filled_by
    sources = Hash.new { |h, k| h[k] = [] }
    names = @accounts.to_h { |a| [a.id, a.name] }
    # CapHive records: the events whose recipe writes to the job this account does
    @kinds.each do |account_id, kind|
      events = FundLedgerHelper::LEDGER_EVENTS.reject { |e| FundLedgerAccountsHelper::FLA_NOT_RECORDS.include?(e[:key]) }
                                              .select { |e| e[:lines].any? { |line| line.first == kind } }.map { |e| FundLedgerHelper.fill(e[:event]) }
      sources[account_id] << [:records, "#{events.to_sentence} (the #{FundLedgerSystemAccount.label(kind)} job)"] if events.any?
    end
    # Uploads: the mapping rules that place rows here, and the accounts whose uploads settle against this one
    @rules.reject(&:excluded).group_by(&:financial_statement_account_id).each do |account_id, rules|
      sources[account_id] << [:uploads, "mapping #{'rule'.pluralize(rules.size)} #{rules.map(&:key_label).to_sentence}"]
    end
    @settles.group_by { |_from, to| to }.each do |account_id, pairs|
      sources[account_id] << [:uploads, "the other side of uploads into #{pairs.filter_map { |from, _| names[from] }.to_sentence}"]
    end
    # Journal vouchers: approved journals with a line on the account (one grouped count over journal lines)
    FundLedgerJournalLine.joins(:journal).where(fund_ledger_journals: { fund_id: @fund.id, status: "approved" })
                         .group(:financial_statement_account_id).count.each do |account_id, count|
      sources[account_id] << [:journals, "#{count} approved #{'line'.pluralize(count)}"]
    end
    # Adjustments (splits): what a split moves into an account, and what it takes out of the job it splits
    by_kind = @kinds.invert
    FundLedgerSplit.where(fund_id: @fund.id).includes(:account).find_each do |split|
      sources[split.financial_statement_account_id] << [:adjustments, "#{split.rule_label}, moved here from #{split.info[:label].downcase_first}"]
      from = by_kind[split.info[:kind]]
      sources[from] << [:adjustments, "#{split.rule_label} moves to #{split.account.name}"] if from
    end
    sources
  end

  # [entry_type, rule name] => { "count", "period", "balance", "names" } of the entries each rule took; "names" =
  # [[name, period amount]] for the rule's story (from the calculation already made: no query)
  def rule_previews
    previews = Hash.new { |h, k| h[k] = { "count" => 0, "period" => 0.to_d, "balance" => 0.to_d, "names" => [] } }
    @result.assignments.each do |pair, rule|
      # Rules are keyed by entry type + rule name ("" = any name)
      preview = previews[[rule["entry_type"], rule["name"].to_s]]
      preview["count"] += 1
      preview["period"] += @result.pairs[pair]["period"]
      preview["balance"] += @result.pairs[pair]["balance"]
      preview["names"] << [pair.last, @result.pairs[pair]["period"]]
    end
    previews
  end
end
