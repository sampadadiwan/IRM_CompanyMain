module AccountEntryAllocation
  # Works out the tracking amount of every entry a run is about to save, so formulas that add up tracking
  # amounts later in the same run read correct figures. One instance per run, shared through
  # ctx[:tracking_amounts]; nil when it does not apply, and then nothing changes.
  #
  # Same rule as TrackingCurrencyJob#convert_account_entries (which still fills whatever is left at 0):
  # amount x the fund's accepted rate on or before the entry's own date; "Percentage" entries are 1:1.
  # It overwrites, so an amount copied by #dup from a fund-level or master fund entry cannot survive.
  # Uploaded entries never pass through here.
  #
  # Worked examples H1-H3, E1-E7, X1, X2 - docs/modules/allocation/tracking_amounts_in_run_design.md
  class TrackingAmounts
    FLAG = "ALLOCATION_TRACKING_IN_RUN".freeze
    # MySQL's LIKE '%Percentage%' in the job is case-insensitive, so this is too
    PERCENTAGE = /percentage/i

    # The one test of whether tracking currency applies to a fund, shared by the run, the repair and the
    # totals fix: the entity has it switched on, and the fund tracks a currency other than its own.
    def self.applicable?(fund)
      fund.entity.permissions.enable_tracking_currency? && fund.has_tracking_currency?
    end

    def self.enabled? = ENV[FLAG] == "true"

    # E5, X2 - nil unless the env flag is on and tracking currency applies to the fund
    def self.for_run(fund)
      new(fund) if enabled? && applicable?(fund)
    end

    # Dates that had entries to convert but no accepted rate (X1)
    attr_reader :missing_dates

    def initialize(fund)
      @fund = fund
      @rates = {}
      @missing_dates = Set.new
    end

    # Sets tracking_amount_cents on each attribute hash, in place, just before insert_all
    def fill(rows)
      rows.each { |row| row["tracking_amount_cents"] = cents_for(row) }
    end

    # The tracking amount, in cents, of one entry given its attributes
    def cents_for(row)
      # Rounded as the amount_cents column stores it, which is what the job multiplies
      amount = row["amount_cents"].to_d
      # NaN / Infinity: leave it to AccountEntrySqlite.insert_all, which reports the formula and folio
      return 0 unless amount.finite?

      # E2 - percentages are not money: 1:1
      return amount.round(2) if row["name"].to_s.match?(PERCENTAGE)

      # X1 - no rate: 0, which the nightly job fills once a rate exists
      rate = rate_on(row["reporting_date"])
      rate ? (amount.round(8) * rate).round(2) : 0
    end

    private

    # E4 - each entry's own date; looked up once per date
    def rate_on(date)
      return if date.blank?

      date = date.to_date
      return @rates[date] if @rates.key?(date)

      # The live fund's lookup, as the job uses. nil means no accepted rate; any other failure is raised.
      @rates[date] = @fund.get_exchange_rate(@fund.currency, @fund.tracking_currency, date)&.rate
      @missing_dates << date unless @rates[date]
      @rates[date]
    end
  end
end
