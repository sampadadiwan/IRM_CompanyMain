# Statements tab (list + Generate), the statement view, Regenerate, Lock and the Excel / PDF
# downloads. Generate and Lock refusals come back as flash alerts with the guard's message.
# Worked examples H12, H15, H19, H20, E1, E25, X1, X2, X3, X8, X9, X13, X14 —
# openspec/changes/fund-financial-statements/design.md#worked-examples
class FinancialStatementsController < ApplicationController
  include FinancialStatementFundContext

  before_action :set_fund_from_params, only: %i[index create setup setup_home]
  before_action :set_financial_statement, only: %i[show regenerate lock check_drift legs support]
  after_action :verify_authorized

  # GET /financial_statements?fund_id= — the Statements tab, or the set-up screen for a new fund
  def index
    authorize FinancialStatement.new(fund: @fund, entity_id: @fund.entity_id)
    # No settings row yet = the fund hasn't started: the view shows the two set-up choices
    @setting = FinancialStatementSetting.find_by(fund_id: @fund.id)
    # Newest period first, with what each row shows preloaded (runs for state, locker for "Locked by")
    @financial_statements = policy_scope(FinancialStatement).where(fund_id: @fund.id).order(end_date: :desc, start_date: :desc)
                                                            .includes(:statements_allocation_run, :accounting_allocation_run, :locked_by)
    # Pre-fills the Generate form with the next period to do
    @period_start, @period_end = default_generate_period
    fund_breadcrumbs("Statements")
  end

  # GET /financial_statements/setup_home?fund_id= — fund-ledger-simplify K9: the ⚙ Setup page. One list of every setting:
  # layouts, statement settings and, for entities with the fund ledger, the ledger's setup and settings (Xero too)
  def setup_home
    authorize FinancialStatement.new(fund: @fund, entity_id: @fund.entity_id), :index?
    @setting = FinancialStatementSetting.find_by(fund_id: @fund.id)
    # The ledger part only where the entity offers it (CapHive support switches it on)
    if @fund.entity.permissions.enable_fund_ledger?
      @ledger_setting = FundLedgerSetting.find_or_initialize_by(fund_id: @fund.id) { |ls| ls.entity_id = @fund.entity_id }
      # What Switch on still needs, the conflicts and accounts without an offset account (moved here from the old Overview)
      @check = FundLedgerSwitchCheck.new(@fund, @ledger_setting)
      @progress = FundLedgerSetupProgress.new(@fund, @ledger_setting, @check)
      # An any-name rule feeding Bank: the entry names it catches, to pick the bank statement balance from (H6).
      # Fund-level rows of one entry type only, de-duplicated in SQL (CLAUDE.md large-table hygiene)
      @conflict_names = @check.conflicts.select { |c| c[:bank] && c[:rule].name.blank? }.to_h do |c|
        names = AccountEntry.where(fund_id: @fund.id, capital_commitment_id: nil, deleted_at: nil, entry_type: c[:rule].entry_type)
                            .unscope(:order).distinct.limit(50).pluck(:name)
        [c[:rule].id, names.sort]
      end
    end
    fund_breadcrumbs("Setup")
  end

  # POST /financial_statements/setup?fund_id= — "Set up manually": settings, core statements, formula
  def setup
    authorize FinancialStatement.new(fund: @fund, entity_id: @fund.entity_id)
    # Idempotent: a second click changes nothing
    FinancialStatementSetup.ensure!(@fund)
    # Next step for the user is the Mapping tab
    redirect_to financial_statement_mappings_path(fund_id: @fund.id),
                notice: "Financial statements are set up. Add the fund's accounts and map its entries to them."
  end

  # GET /financial_statements/:id (.xlsx / .pdf)
  def show
    @fund = @financial_statement.fund
    # Rendered statements: frozen copy when locked, live layout + figures when ready. Skipped while
    # generating or failed (the page polls every 5 s and shows no figures then)
    @statements = %w[ready locked].include?(@financial_statement.state) ? @financial_statement.statements : []
    # The statement switcher: the chosen statement, else the first (Balance Sheet)
    @definition_id = (params[:definition_id].presence || @statements.first&.dig("definition_id")).to_i
    @current = @statements.find { |s| s["definition_id"].to_i == @definition_id } || @statements.first
    # Fund ledger (⑧): figures are clickable when the ledger built this statement (H18), and the tax-type summary
    @ledger = ledger_context_for(@financial_statement)
    fund_breadcrumbs(@financial_statement.period_label)
    respond_to do |format|
      format.html
      # H19: one sheet per statement
      format.xlsx do
        send_data FinancialStatementXlsx.new(@financial_statement).to_stream.read, filename: export_filename("xlsx"),
                                                                                   type: Mime[:xlsx].to_s
      end
      # H19: one section per statement, DRAFT watermark on drafts
      format.pdf do
        send_data FinancialStatementPdf.new(@financial_statement).render, filename: export_filename("pdf"), type: "application/pdf"
      end
    end
  end

  # POST /financial_statements?fund_id= — Generate statements for a period (E1: same period regenerates)
  def create
    authorize FinancialStatement.new(fund: @fund, entity_id: @fund.entity_id)
    # Dates arrive in the locale's format from the date inputs
    start_date = fs_parse_date(params.dig(:financial_statement, :start_date))
    end_date = fs_parse_date(params.dig(:financial_statement, :end_date))
    # Guards, the Draft record and the statements run; raises Refused with the user's message
    statement = FinancialStatementGenerate.call(fund: @fund, start_date:, end_date:, user: current_user)
    # The statement view polls itself until the run is done
    redirect_to financial_statement_path(statement), notice: "Generating statements for #{statement.period_label}. This page updates when they are ready."
  rescue FinancialStatementGenerate::Refused => e
    Rails.logger.info { "FinancialStatementsController#create refused for fund #{@fund.id}: #{e.message}" }
    redirect_to financial_statements_path(fund_id: @fund.id), alert: e.message
  end

  # POST /financial_statements/:id/regenerate (X3 refused when locked)
  def regenerate
    # Same period, same record: Generate's guards apply (locked, run in progress, ...)
    statement = FinancialStatementGenerate.call(fund: @financial_statement.fund, start_date: @financial_statement.start_date,
                                                end_date: @financial_statement.end_date, user: current_user)
    redirect_to financial_statement_path(statement, definition_id: params[:definition_id]), notice: "Regenerating statements for #{statement.period_label}."
  rescue FinancialStatementGenerate::Refused => e
    redirect_to financial_statement_path(@financial_statement, definition_id: params[:definition_id]), alert: e.message
  end

  # PATCH /financial_statements/:id/lock (X8, X9 refused)
  def lock
    # Refuses unless ready, nothing unmapped and every check passed or skipped
    # Fund ledger D11: a reason is required when the cash check warns (FinancialStatementLock refuses otherwise)
    FinancialStatementLock.call(@financial_statement, user: current_user, reason: params[:lock_reason])
    redirect_to financial_statement_path(@financial_statement, definition_id: params[:definition_id]),
                notice: "Statements for #{@financial_statement.period_label} are locked."
  rescue FinancialStatementLock::Refused => e
    redirect_to financial_statement_path(@financial_statement, definition_id: params[:definition_id]), alert: e.message
  end

  # POST /financial_statements/:id/check_drift — "Check now": compares the locked figures with today's records in the
  # background (a full recalculation); the page shows the stored result and when it was checked
  def check_drift
    FinancialStatementDriftJob.perform_later(@financial_statement.id)
    redirect_to financial_statement_path(@financial_statement, definition_id: params[:definition_id]),
                notice: "Comparing #{@financial_statement.period_label} with today's records. Refresh in a minute to see the result."
  end

  # Review A3 / E90: the "Ledger support as locked" file — a short-lived link to it, after the statement is authorized
  # (the file itself sits in a private folder no one else can list)
  def support
    authorize @financial_statement, :support?
    document = FundLedgerLockSupportJob.document_for(@financial_statement)
    if document
      redirect_to document.file.url(expires_in: 5.minutes), allow_other_host: true
    else
      redirect_to financial_statement_path(@financial_statement), alert: "The ledger support is still being prepared. Try again in a minute."
    end
  end

  # Fund ledger drill-down (H18, E40, E41): every leg behind one figure, in a turbo frame inside a popup. Only the
  # figures the ledger derives (this period, year to date, balance) for an account of this fund.
  DRILL_COLUMNS = %w[period ytd balance].freeze

  def legs
    authorize @financial_statement, :legs?
    statement = @financial_statement
    @account = FinancialStatementAccount.where(fund_id: statement.fund_id).find(params[:account_id])
    @column = DRILL_COLUMNS.include?(params[:column]) ? params[:column] : "balance"
    context = FundLedgerContext.for(statement.fund, start_date: statement.start_date, end_date: statement.end_date)
    raise ActiveRecord::RecordNotFound unless context

    from = { "balance" => context.base_date, "period" => statement.start_date, "ytd" => statement.fy_start }.fetch(@column)
    figure = statement.figures.dig(@account.id, @column).to_d
    legs = FundLedgerLegs.new(context, account: @account, from:, to: statement.end_date, figure_cents: figure)
    @legs = legs.page(params[:page])
    # H25: each line's other side (transaction key → account names), from the transactions just built — no extra query
    @other_sides = legs.other_sides
    @fund = statement.fund
    render layout: false
  rescue FundLedgerContext::SpansGoLive
    raise ActiveRecord::RecordNotFound
  end

  private

  # The fund ledger context for a statement set, or nil (ledger off, before go-live, permission off)
  def ledger_context_for(statement)
    return nil unless policy(statement).legs?

    FundLedgerContext.for(statement.fund, start_date: statement.start_date, end_date: statement.end_date)
  rescue FundLedgerContext::SpansGoLive
    nil
  end

  # X14: another entity's statement is not found
  def set_financial_statement
    # X14: scoped to the user's entity, so another entity's id is not found
    @financial_statement = policy_scope(FinancialStatement).find(params[:id])
    # H20 / X13: show for read access; regenerate / lock need update access
    authorize @financial_statement
  end

  # The quarter after the latest statement set, else the last completed quarter
  def default_generate_period
    latest = @financial_statements.first
    # Continue from the latest set; a fund's first set defaults to the last completed quarter
    end_date = latest ? (latest.end_date + 1).end_of_quarter : (Time.zone.today.beginning_of_quarter - 1)
    # Never suggest a period that hasn't ended yet
    end_date = Time.zone.today.beginning_of_quarter - 1 if end_date >= Time.zone.today
    [end_date.beginning_of_quarter, end_date]
  end

  # alpha-fund-i-financial-statements-2026-09-30-draft.pdf (machine date format: a filename, not display text)
  def export_filename(ext)
    "#{@fund.name.parameterize}-financial-statements-#{@financial_statement.end_date.strftime('%Y-%m-%d')}#{'-draft' unless @financial_statement.locked?}.#{ext}"
  end
end
