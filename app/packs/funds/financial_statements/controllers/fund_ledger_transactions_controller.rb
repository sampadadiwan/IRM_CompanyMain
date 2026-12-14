# ⑨ Transactions page (day book) of a ledger fund: every transaction since go-live with its debit and credit lines,
# filtered by dates, source, account, search, or one transaction (the drill-down popup's "Both sides"). With an account
# chosen it is that account's ledger, with a running balance (mocks/day_book.html B and C). Read only.
# Download Excel builds the same filtered list in a background job (FundLedgerDayBookDownloadJob): a large fund's file
# never ties up a web request.
# fund_id comes from the query string (only funds the user can see); authorized by FundLedgerSettingPolicy#transactions?
# Worked examples H23, H24, E60–E69, X23–X25 — openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class FundLedgerTransactionsController < ApplicationController
  include FinancialStatementFundContext

  LEDGER_OFF = "The ledger is off for this fund, so there are no transactions to download.".freeze
  DOWNLOAD_QUEUED = "Your Excel download is being prepared. You'll get a link here when it's ready, and a copy by email.".freeze

  before_action :set_setting
  after_action :verify_authorized

  def index
    # X23 / X24: another firm's fund is not found; no Fund ledger permission or no read access is refused
    authorize @setting, :transactions?
    fund_breadcrumbs(FundLedgerTerms.t(:day_book))
    # E66: the ledger is off — the page says so and reads nothing
    return unless @setting.active?

    load_filter
    paginate
  end

  # E67 / E68: queue the Excel file for the page's filters; the user gets an alert with the link, and an email
  def download
    # X25: the same access as the page
    authorize @setting, :transactions?
    # E69: nothing to download while the ledger is off
    return redirect_to fund_ledger_transactions_path(fund_id: @fund.id), alert: LEDGER_OFF unless @setting.active?

    # The filters as the page resolved them (unknown values already dropped; nothing is worked out here)
    filters = FundLedgerDayBookFilter.new(@fund, @setting, params).to_params
    FundLedgerDayBookDownloadJob.perform_later(fund_id: @fund.id, filters: filters.stringify_keys, user_id: current_user.id)
    redirect_to fund_ledger_transactions_path(filters.merge(fund_id: @fund.id)), status: :see_other, notice: DOWNLOAD_QUEUED
  end

  # GET /fund_ledger_transactions/explain?fund_id=&txn= — fund-ledger-simplify Layer 2: how ONE transaction was worked out
  # (the record, its date, the fixed recipe, the fund's accounts and adjustments, the lines). Loaded lazily into the
  # transaction's card when its "How was this worked out?" opens, so the list itself runs none of these queries.
  # Only the transaction's own kind is built (FundLedgerDayBook only:), from the ledger start date
  def explain
    authorize @setting, :transactions?
    key = params[:txn].to_s
    kind = FundLedgerDayBook.kind_for_key(key)
    return head(:not_found) unless @setting.active? && kind

    @row = explain_book(key, kind).filter(key:).first
    return head(:not_found) unless @row

    @opening_id = FundLedgerJournal.where(fund_id: @fund.id, kind: "opening").pick(:id)
    @frame_id = "fl_explain_#{key.parameterize}"
    render layout: false
  end

  private

  # The day book that holds one transaction: a valuation's dates come from its key ("valuation:since:to"); every other
  # kind is looked up from the ledger start date to the far end of its dates (calls can be due after today)
  def explain_book(key, kind)
    context = FundLedgerContext.new(@fund, @setting)
    if kind == "valuation"
      _kind, since, to = key.split(":")
      FundLedgerDayBook.new(context, from: Date.parse(since) + 1, to: Date.parse(to), only: [kind])
    else
      FundLedgerDayBook.new(context, from: @setting.go_live_eve, to: Time.zone.today + 10.years, only: [kind])
    end
  rescue Date::Error
    FundLedgerDayBook.new(context, from: @setting.go_live_eve, to: @setting.go_live_eve, only: [kind])
  end

  def set_setting
    set_fund_from_params
    @setting = FundLedgerSetting.find_or_initialize_by(fund_id: @fund.id) { |s| s.entity_id = @fund.entity_id }
  end

  # The filtered day book, and the instance variables the page reads
  def load_filter
    @filter = FundLedgerDayBookFilter.new(@fund, @setting, params)
    %i[from to accounts source account search txn before counts rows debit_total credit_total balances closing].each do |name|
      instance_variable_set(:"@#{name}", @filter.public_send(name))
    end
  end

  # 50 transactions a page
  def paginate
    @pages = [(@rows.size.to_f / FundLedgerDayBook::PER_PAGE).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @page_rows = @rows.slice((@page - 1) * FundLedgerDayBook::PER_PAGE, FundLedgerDayBook::PER_PAGE) || []
  end
end
