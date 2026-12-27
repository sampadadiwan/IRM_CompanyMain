# frozen_string_literal: true

# The capital account of a fund, or of one investor in it, on three bases: the quarter, the financial year so far, and since the start
# (investor_positions, view capital_account). From the opening balance through each movement to the closing one.
#
# Why it exists (Dec 27, 2026): "walk me from Bharat's opening balance to the closing" took a lookup for each line, and "the quarter, year to date and
# since inception" three times that. Many firms store the three as entries of their own ("Quarterly X", "YTD X", "Since Inception X"); they were
# then added together, or a balance was added up over its quarters.
#
# What the firm stores is read as it is. What it does not store is worked out from the entries of the period, the calls and the payments, and the
# row says so. No rule is run and nothing is saved.
#
#   split_by nothing   the lines of one account (CapitalAccountLines)
#   split_by investor  each investor's opening, movement, closing and unfunded commitment (CapitalAccountInvestors)
#   split_by company   each company at cost and at value (CapitalAccountCompanies)
class CapitalAccount
  Refused = FundMoneyReading::Refused
  SPLITS = %w[investor company].freeze
  NOT_KEPT = "Account entries are not open to you, so there is no capital account to read."

  # What one account is made from. whole: gives the same books of the whole fund, when one investor's own do not show what the balance follows. days: the closing dates the opening balances are read on, :quarter and :year; nil when nothing came before
  Books = Struct.new(:data, :fund, :ledger, :money, :spans, :days, :as_of, :notes, :who, :folios, :whole, keyword_init: true) do
    def amount(cents) = data.amount(cents, fund.id)
    def whole? = folios.nil?
  end

  # @param fund_id [Integer] one fund
  # @param folios [Array<InvestorPositionFolios::Folio>, nil] one investor's in that fund; nil for the whole fund
  # @param as_of [String, nil] ISO day; the last period run by then is read
  # @param name [String, nil] only figures with these words in their name
  def initialize(user:, fund_id:, folios: nil, as_of: nil, split_by: nil, name: nil)
    @user = user
    @folios = folios
    @asked = as_of.presence
    @split = split_by.presence
    @name = name.to_s.squish.presence
    @data = FundFeeData.new(user:, fund_id:)
  end

  # Those who may read the ledger: the fund's own staff (FundFees.for?), where account entries are switched on
  def self.for?(user) = FundFees.for?(user) && McpAreas.open?(user, "account_entries")

  # @return [Array<Hash>]
  def rows
    raise Refused, NOT_KEPT unless self.class.for?(@user)

    @data.check_funds
    raise Refused, "name goes with one account: leave split_by out." if @name && @split

    even(case @split
         when "investor" then CapitalAccountInvestors.new(books).rows
         when "company" then CapitalAccountCompanies.new(books).rows
         else CapitalAccountLines.new(books, name: @name).rows
         end)
  end

  private

  def books
    own = Books.new(data: @data, fund:, ledger:, spans:, as_of:, folios: @folios, days: { quarter: day_before(spans[:quarter].first), year: day_before(spans[:year].first) },
                    money: CapitalAccountMoney.new(user: @user, data: @data, spans:), notes: period_notes, who: @folios ? @folios.first.investor : "The whole fund")
    own.whole = lambda {
      own.dup.tap do |all|
        all.folios = nil
        all.ledger = CapitalAccountEntries.new(@data, nil)
      end
    }
    own
  end

  def fund = @fund ||= @data.visible(::Fund).find(@data.funds.keys.first)
  def ledger = @ledger ||= CapitalAccountEntries.new(@data, @folios&.map(&:id))

  # The three periods, all ending on the day read. The year is the fund's own financial year
  def spans
    @spans ||= { quarter: as_of.beginning_of_quarter..as_of, year: fund.start_of_financial_year_date(as_of).to_date..as_of, start: FundFeePeriod::START..as_of }
  end

  # ---- The day ---------------------------------------------------------------------------------------------------------------------------

  # The last day a finished run ended on, up to the day asked for. A run may be for the fees alone: one with a closing balance comes first, unless
  # its very day was asked for. Books that were only ever uploaded have no run: the last closing balance then
  def as_of
    @as_of ||= begin
      upto = [wanted_day || today, today].min
      (wanted_day if ends.include?(wanted_day)) || last_end(upto) || ledger.last_closing(upto) ||
        raise(Refused, "No accounts have been run for #{fund.name}#{" up to #{date(upto)}" if wanted_day}, so there is no capital account to read.")
    end
  end

  def wanted_day
    @wanted_day ||= @asked && Date.iso8601(@asked)
  rescue Date::Error
    raise Refused, "as_of is written YYYY-MM-DD."
  end

  def today = Time.zone.today
  def date(day) = I18n.l(day)
  def ends = @ends ||= @data.runs.all.select(&:finished?).map(&:to).uniq

  # The last end of a run up to a day, one with a closing balance when there is any
  def last_end(upto)
    before = ends.select { |day| day <= upto }.sort.reverse
    (before.find { |day| ledger.closing_on?(day) } if ledger.balance_names(:closing).any?) || before.first
  end

  # The closing day of the period before. nil: the fund's first period
  def day_before(first) = ends.any? ? last_end(first - 1) : ledger.last_closing(first - 1)

  # Runs to a later day that did not finish: the user may think that the accounts are further than they are
  def stopped_later
    later = @data.runs.newest.select { |run| !run.finished? && run.to > as_of && run.to <= [wanted_day || today, today].min }.map(&:to).max
    "A later run, to #{date(later)}, stopped on an error or has not finished: these are the accounts before it" if later
  end

  def period_notes
    late = [spans[:quarter], spans[:year]].map { |span| [span.first - 1, day_before(span.first)] }.uniq.select { |due, found| found && found != due }
    [("No accounts have been run to #{date(wanted_day)}. These are to #{date(as_of)}, the last period run by then" if wanted_day && wanted_day != as_of), stopped_later,
     *late.map { |due, found| "No run ended on #{date(due)}: the balance before is of #{date(found)}" }, *@data.run_note(fund.id, spans[:quarter])].compact
  end

  # Every row with the same columns, and none that is empty in all of them
  def even(rows)
    columns = rows.flat_map(&:keys).uniq.reject { |column| column != :row_type && rows.all? { |row| row[column].nil? } }
    even_rows = rows.map { |row| columns.index_with { |column| row[column] } }
    rows.is_a?(CutList) ? CutList.new(even_rows, total_count: rows.total_count) : even_rows
  end
end
