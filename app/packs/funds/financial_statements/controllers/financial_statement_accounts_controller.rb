# Statement accounts: add, edit, delete. Saving a fund's first account sets the fund up (core
# statements, settings, statement formula) and places the account on its default statement.
# Worked examples H1, H21, X5, X6 — openspec/changes/fund-financial-statements/design.md#worked-examples
class FinancialStatementAccountsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_account, only: %i[show edit update destroy]
  after_action :verify_authorized

  def new
    @fund = policy_scope(Fund).find(params[:fund_id])
    # Pre-selects a type when opened from a section ("+ Add" next to Assets)
    @account = FinancialStatementAccount.new(fund: @fund, entity_id: @fund.entity_id, account_type: params[:account_type].presence || "expense")
    authorize @account
    fund_breadcrumbs("New account")
  end

  def create
    # Only funds the user can see; fund and entity are never taken from the form
    @fund = policy_scope(Fund).find(params.dig(:financial_statement_account, :fund_id))
    @account = FinancialStatementAccount.new(account_params.merge(fund: @fund, entity_id: @fund.entity_id))
    authorize @account
    saved = false
    ActiveRecord::Base.transaction do
      # H1/H21: the first account sets the fund up
      setup = FinancialStatementSetup.new(@fund)
      setup.ensure!
      saved = @account.save
      # Placed under its section of the Balance Sheet / P&L unless the user opted out
      setup.place_account(@account) if saved && params[:place] != "0"
      # Fund ledger: settles against / tax type (only when the entity offers the ledger)
      saved &&= save_ledger_setting
      raise ActiveRecord::Rollback unless saved
    end
    # Back to the tab the form came from (keeps the preview period)
    if saved
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), notice: "Account #{@account.name} added."
    else
      # X5: a duplicate name (or other invalid input) re-renders the form with the error
      fund_breadcrumbs("New account")
      render :new, status: :unprocessable_content
    end
  end

  # GET /financial_statement_accounts/:id — fund-ledger-simplify K4 (mocks/simplify/03_account.html): the account page.
  #   ?tab=ledger (default) · filled · settings;  ?from= &to= the period (default: the newest statement set)
  # Ledger on: the account's lines from the day book (FundLedgerDayBook — the same transactions as the statements and
  # All transactions), with the opening balance before From. Ledger off: the fund-level entries its mapping rules send here.
  ACCOUNT_TABS = %w[ledger filled settings].freeze
  LEDGER_PER_PAGE = 200

  def show
    @tab = ACCOUNT_TABS.include?(params[:tab]) ? params[:tab] : "ledger"
    @setting = FundLedgerSetting.find_by(fund_id: @fund.id) if @fund.entity.permissions.enable_fund_ledger?
    @ledger_on = @setting&.active? || false
    # The period chooser: the fund's statement sets (and "since the ledger start date"); default the newest
    @periods = helpers.fl_account_periods(@fund, @setting)
    @from, @to = chosen_period
    # The ledger values holdings at several dates and asks the same price / FX rate again and again: reuse each
    # answer for this request (the caches fund ratio runs use; Valuation and rate writes clear them, and a GET writes none)
    FxRateResolver.with_cache { PriceResolver.with_cache { load_ledger } } if @tab == "ledger"
    load_filled if @tab == "filled"
    fund_breadcrumbs(@account.name)
  end

  def edit
    fund_breadcrumbs("Edit #{@account.name}")
  end

  def update
    # Type / behaviour / sign changes show up in the next preview and the next generation
    saved = false
    ActiveRecord::Base.transaction do
      saved = @account.update(account_params) && save_ledger_setting
      raise ActiveRecord::Rollback unless saved
    end
    if saved
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), notice: "Account #{@account.name} saved."
    else
      fund_breadcrumbs("Edit #{@account.name}")
      render :edit, status: :unprocessable_content
    end
  end

  # X6: refused while a rule or a statement row uses it, naming them
  def destroy
    # X6: before_destroy refuses (with the rule names) while anything uses the account
    if @account.destroy
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), notice: "Account #{@account.name} deleted."
    else
      redirect_to return_path(financial_statement_mappings_path(fund_id: @fund.id)), alert: @account.errors.full_messages.to_sentence
    end
  end

  private

  # The period from ?from= / ?to= (any dates, e.g. from All transactions), else the newest of the chooser's periods, else
  # this financial year to date
  def chosen_period
    # The chooser sends "from..to" (ISO dates)
    params[:from], params[:to] = params[:period].to_s.split("..", 2) if params[:period].present?
    from = Date.local_parse(params[:from].to_s) if params[:from].present?
    to = Date.local_parse(params[:to].to_s) if params[:to].present?
    return [from, [to, from].max] if from && to

    _label, from, to = @periods.first
    return [from, to] if from

    year_start = (FinancialStatementSetting.find_by(fund_id: @fund.id) || FinancialStatementSetup.default_setting(@fund)).fiscal_year_start(Time.zone.today)
    [year_start, Time.zone.today]
  rescue ArgumentError, TypeError
    @periods.first&.drop(1) || [Time.zone.today.beginning_of_year, Time.zone.today]
  end

  # Ledger tab. Ledger on: @rows (day-book rows touching the account), @opening (the balance before From — a Balance Sheet
  # account's since the ledger start date, a P&L account's for the year so far), one page of them. Ledger off: @entries
  def load_ledger
    return @entries = helpers.fl_account_mapped_entries(@account, @from, @to) unless @ledger_on

    eve = @setting.go_live_eve
    @from = [@from, eve].max
    @to = [@to, @from].max
    context = FundLedgerContext.for(@fund, start_date: @setting.go_live_date, end_date: [@to, @setting.go_live_date].max)
    # The valuation (a value per holding, the costly part) only for the two accounts it moves
    valued = %w[fv_adjustment unrealised_gain].map { |k| context.system_account_id(k) }
    only = valued.include?(@account.id) ? nil : FundLedgerDayBook::KEY_KINDS.values - ["valuation"]
    @rows = FundLedgerDayBook.new(context, from: @from, to: @to, only:).filter(account_id: @account.id)
    @opening = opening_balance(context, eve, only)
    @opening_id = FundLedgerJournal.where(fund_id: @fund.id, kind: "opening").pick(:id)
    @pages = [(@rows.size.to_f / LEDGER_PER_PAGE).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
  rescue FundLedgerContext::SpansGoLive
    @rows = []
    @opening = 0
    @pages = @page = 1
  end

  # The balance the ledger starts from: a Balance Sheet account counts from the go-live eve; a P&L account from the start
  # of the financial year its period is in (never before the eve). Nothing before From → 0
  def opening_balance(context, eve, only)
    since = if @account.behaviour == "movement"
              fy = (FinancialStatementSetting.find_by(fund_id: @fund.id) || FinancialStatementSetup.default_setting(@fund)).fiscal_year_start(@from)
              [fy, eve].max
            else
              eve
            end
    return 0 if since >= @from

    FundLedgerDayBook.new(context, from: since, to: @from - 1, only:).balance(@account.id)
  end

  # "How it's filled": the four sources for this account and its other side
  def load_filled
    @system_kind = @account.ledger_system_accounts.pick(:kind)
    @rules = FinancialStatementMappingRule.where(fund_id: @fund.id, financial_statement_account_id: @account.id).order(:entry_type, :name).to_a
    # Accounts whose uploads settle against this one (it is their other side)
    @offset_for = FundLedgerAccountSetting.where(fund_id: @fund.id, settles_against_account_id: @account.id).includes(:account).filter_map(&:account).sort_by(&:name)
    @other_side = @account.ledger_setting&.settles_against
    @journal_count = FundLedgerJournalLine.joins(:journal).where(financial_statement_account_id: @account.id, fund_ledger_journals: { fund_id: @fund.id, status: "approved" })
                                          .distinct.count(:fund_ledger_journal_id)
    @splits_in = FundLedgerSplit.where(fund_id: @fund.id, financial_statement_account_id: @account.id).order(:id).to_a
    # The newest uploaded row the rules send here, to show its two lines (only the columns shown)
    @example = example_upload if @other_side
  end

  def example_upload
    exact = @rules.reject { |r| r.excluded || r.name.blank? }
    any_types = @rules.reject(&:excluded).select { |r| r.name.blank? }.map(&:entry_type)
    scope = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, cumulative: [false, nil])
    exact_scope = exact.map { |r| scope.where(entry_type: r.entry_type, name: r.name) }
    candidates = exact_scope + (any_types.empty? ? [] : [scope.where(entry_type: any_types)])
    candidates.filter_map { |q| q.order(reporting_date: :desc).pick(:reporting_date, :entry_type, :name, :amount_cents) }.max_by(&:first)
  end

  def set_account
    @account = policy_scope(FinancialStatementAccount).find(params[:id])
    @fund = @account.fund
    authorize @account
  end

  # Fund ledger (openspec/changes/fund-ledger-derived, ①): the account's settles-against account and tax type, saved
  # with the account. Only when the entity offers the ledger and the form sent the fields; errors land on the account
  # so the form shows them (X6, E43). Worked examples H3, X6, X7, E43.
  def save_ledger_setting
    return true unless @fund.entity.permissions.enable_fund_ledger? && params.key?(:fund_ledger_account_setting)

    attrs = params.expect(fund_ledger_account_setting: %i[settles_against_account_id tax_type])
    # Nothing chosen and nothing saved before: no empty settings row
    return true if @account.ledger_setting.nil? && attrs[:settles_against_account_id].blank? && attrs[:tax_type].blank?

    setting = @account.ledger_setting || @account.build_ledger_setting(fund: @fund, entity_id: @fund.entity_id)
    setting.assign_attributes(settles_against_account_id: attrs[:settles_against_account_id].presence, tax_type: attrs[:tax_type].presence)
    return true if setting.save

    setting.errors.full_messages.each { |m| @account.errors.add(:base, m) }
    false
  end

  # fund_id, entity_id are set server-side
  def account_params
    params.expect(financial_statement_account: %i[name account_type behaviour flip_sign])
  end
end
