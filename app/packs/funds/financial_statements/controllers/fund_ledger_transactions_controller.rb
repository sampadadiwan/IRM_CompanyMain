# ⑨ Transactions page (day book) of a ledger fund: every transaction since go-live with its debit and credit lines,
# filtered by dates, source, account, search, or one transaction (the drill-down popup's "Both sides"). With an account
# chosen it is that account's ledger, with a running balance (mocks/day_book.html B and C). Read only.
# fund_id comes from the query string (only funds the user can see); authorized by FundLedgerSettingPolicy#transactions?
# Worked examples H23, H24, E60–E66, X23, X24 — openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class FundLedgerTransactionsController < ApplicationController
  include FinancialStatementFundContext

  after_action :verify_authorized

  def index
    set_fund_from_params
    @setting = FundLedgerSetting.find_or_initialize_by(fund_id: @fund.id) { |s| s.entity_id = @fund.entity_id }
    # X23 / X24: another firm's fund is not found; no Fund ledger permission or no read access is refused
    authorize @setting, :transactions?
    fund_breadcrumbs("Transactions")
    # E66: the ledger is off — the page says so and reads nothing
    return unless @setting.active?

    load_book
    filter_rows
    paginate
  end

  private

  # The date range (E62: never before the go-live eve, the opening balance's date; To defaults to today and is never
  # before From) and the book for it
  def load_book
    eve = @setting.go_live_eve
    @from = [fs_parse_date(params[:from]) || eve, eve].max
    @to = fs_parse_date(params[:to]) || Time.zone.today
    @to = @from if @to < @from
    # The context's own period starts on go-live (it refuses one straddling it) and ends no earlier
    context = FundLedgerContext.for(@fund, start_date: @setting.go_live_date, end_date: [@to, @setting.go_live_date].max)
    @book = FundLedgerDayBook.new(context, from: @from, to: @to)
    @accounts = @book.accounts.values.sort_by(&:name)
    # Allowlisted filters only: a source the page knows, an account of this fund
    @source = params[:source] if FundLedgerDayBook::SOURCES.key?(params[:source]) || params[:source] == "records"
    @account = @book.accounts[params[:account_id].to_i]
    @search = params[:search].to_s.strip.presence
    @txn = params[:txn].presence
    # C: the account's balance before From (only when From is after the go-live eve; nothing counts before it)
    @before = @account && @from > eve ? FundLedgerDayBook.new(context, from: eve, to: @from - 1).balance(@account.id) : 0
  end

  def filter_rows
    # Stats cards count every source for the other filters (as the grid would show them); the grid adds the source
    unsourced = @book.filter(account_id: @account&.id, search: @search, key: @txn)
    @counts = FundLedgerDayBook.counts(unsourced)
    @rows = @source ? @book.filter(source: @source, account_id: @account&.id, search: @search, key: @txn) : unsourced
    # Footer totals, for every filtered row (not just this page)
    @debit_total = @rows.sum(&:debit_cents)
    @credit_total = @rows.sum(&:credit_cents)
    return unless @account

    # H24: the account's running balance after each transaction (its natural sign), from the balance before From
    running = @before
    @balances = @rows.to_h { |row| [row.txn.key, running += row.natural_for(@account.id)] }
    @closing = running
  end

  # 50 transactions a page
  def paginate
    @pages = [(@rows.size.to_f / FundLedgerDayBook::PER_PAGE).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @page_rows = @rows.slice((@page - 1) * FundLedgerDayBook::PER_PAGE, FundLedgerDayBook::PER_PAGE) || []
  end
end
