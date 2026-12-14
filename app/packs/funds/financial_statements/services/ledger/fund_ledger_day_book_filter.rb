# ⑨ The Transactions page's filters, applied to the fund's day book — shared by the page (FundLedgerTransactionsController)
# and its Excel download (FundLedgerDayBookDownloadJob), so the file holds exactly what the page shows.
#
#   filter = FundLedgerDayBookFilter.new(fund, setting, params)   # params: from, to, source, account_id, search, txn
#   filter.rows        → the filtered rows, every page (FundLedgerDayBook::Row)
#   filter.counts      → the stats cards' counts (every source, the other filters applied)
#   filter.account     → the chosen account (C), with before / balances / closing for its running balance
#   filter.to_params   → the resolved filters, to hand to the download job
# Only for an active ledger (the caller checks FundLedgerSetting#active?). Unknown values are ignored (E62).
# Worked examples H23, H24, E61, E62, E64 — openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class FundLedgerDayBookFilter
  # Resolved filters: cheap (one small query for the account), read without building the day book
  attr_reader :from, :to, :source, :account, :search, :txn

  def initialize(fund, setting, params)
    @fund = fund
    @setting = setting
    @params = params
    resolve
  end

  # The day book and everything read from it are built on first use only — the download action needs just the
  # resolved filters (to_params), so it never works out the transactions in the web request
  %i[book accounts before counts rows debit_total credit_total balances closing].each do |name|
    define_method(name) do
      load_book
      instance_variable_get(:"@#{name}")
    end
  end

  # The filters as resolved (dates as ISO strings), e.g. for the download job and its file name
  def to_params
    { from: @from.iso8601, to: @to.iso8601, source: @source, account_id: @account&.id, search: @search, txn: @txn }.compact
  end

  # One line naming the filters in use, for the Excel title ("Source: Distributions · Search: portco")
  def label
    [("Source: #{source_name}" if @source), ("Search: #{@search}" if @search), ("One transaction" if @txn)].compact.join(" · ")
  end

  private

  def source_name
    @source == "records" ? "CapHive records" : FundLedgerDayBook.source_label(@source)
  end

  # E62: From is never before the go-live eve (the opening balance's date); To defaults to today and is never before
  # From; a source the page doesn't know or an account of another fund is ignored
  def resolve
    eve = @setting.go_live_eve
    @from = [parse_date(@params[:from]) || eve, eve].max
    @to = parse_date(@params[:to]) || Time.zone.today
    @to = @from if @to < @from
    @source = @params[:source] if FundLedgerDayBook::SOURCES.key?(@params[:source]) || @params[:source] == "records"
    # Only this fund's accounts (another fund's id is simply not found)
    @account = FinancialStatementAccount.find_by(fund_id: @fund.id, id: @params[:account_id].to_i) if @params[:account_id].present?
    @search = @params[:search].to_s.strip.presence
    @txn = @params[:txn].presence
  end

  # The day book for the dates, filtered (once)
  def load_book
    return if @loaded

    @loaded = true
    eve = @setting.go_live_eve
    # The context's own period starts on go-live (it refuses one straddling it) and ends no earlier
    @context = FundLedgerContext.for(@fund, start_date: @setting.go_live_date, end_date: [@to, @setting.go_live_date].max)
    @book = FundLedgerDayBook.new(@context, from: @from, to: @to, only: kinds_needed)
    @accounts = @book.accounts.values.sort_by(&:name)
    # C: the account's balance before From (only when From is after the go-live eve; nothing counts before it)
    @before = @account && @from > eve ? FundLedgerDayBook.new(@context, from: eve, to: @from - 1, only: kinds_needed).balance(@account.id) : 0
    filter
  end

  def filter
    # Stats cards count every source for the other filters (as the grid would show them); the grid adds the source
    unsourced = @book.filter(account_id: @account&.id, search: @search, key: @txn)
    @counts = FundLedgerDayBook.counts(unsourced)
    @rows = @source ? @book.filter(source: @source, account_id: @account&.id, search: @search, key: @txn) : unsourced
    # Footer totals, for every filtered row (not just one page)
    @debit_total = @rows.sum(&:debit_cents)
    @credit_total = @rows.sum(&:credit_cents)
    return unless @account

    # H24: the account's running balance after each transaction (its natural sign), from the balance before From — over
    # ALL its transactions, so a Source or Search filter only hides rows: each row still shows the true balance after
    # it, and the closing balance is the account's (E70)
    running = @before
    @balances = @book.filter(account_id: @account.id).to_h { |row| [row.txn.key, running += row.natural_for(@account.id)] }
    @closing = running
  end

  # The transaction kinds the page can show (nil: all), so nothing else is worked out:
  #   one transaction ("Both sides")             → only its kind; an uploaded entry's popup never values the holdings
  #   an account the valuation doesn't touch     → every kind but the valuation (the costly part: a value per holding)
  def kinds_needed
    return (kind = FundLedgerDayBook.kind_for_key(@txn)) && [kind] if @txn
    return nil unless @account

    valued = %w[fv_adjustment unrealised_gain].map { |k| @context.system_account_id(k) }
    valued.include?(@account.id) ? nil : FundLedgerDayBook::KEY_KINDS.values - ["valuation"]
  end

  # A date from the form or query string; nil for blank or unreadable input (no error on garbage)
  def parse_date(value)
    return nil if value.blank?

    Date.local_parse(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end
end
