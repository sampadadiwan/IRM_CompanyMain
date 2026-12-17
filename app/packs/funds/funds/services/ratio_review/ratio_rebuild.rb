# frozen_string_literal: true

# Works one stored ratio out again, now, with the engine's own calculator, and says whether the result matches the
# stored value. Nothing is saved: FundRatiosJob is never called, no FundRatio is written.
#
# The stored ratio keeps only its value (not the cash flows or components), so a ratio can only be explained by
# rebuilding it. A rebuild that reproduces the stored value is the explanation; one that does not is itself the
# answer: the stored ratio is out of date (rebuilt_differs).
#
# The calculator is the one FundRatiosJob uses (FundRatioCalcInitializer), at the level the ratio is stored at (fund,
# folio, or the investor's folios together). It stays on the result so the input sets can read the same instance, with
# the same caches, that produced the figure.
#
# READ-ONLY, even through rates: FxRateResolver#store_derived creates a `derived` ExchangeRate row when it works out a
# reverse or cross rate. Run every rebuild, and every read of the calculator that follows it, inside
# RatioRebuild.read_only { ... }; the row is rolled back with the rest (X9, plan §3.0 and §8 row 4).
#
# Worked examples E5, E6, E10, E26 (could_not_rebuild), X9 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class RatioRebuild
    # What a rebuild returns. `rebuilt` is the engine's own number (IRR: percent at 2 dp; multiples: a ratio),
    # `cash_flows` the XirrCashflow behind an IRR or MOIC, `calc` the calculator instance, `owner` what it is
    # about (fund, folio, or the investor's KYC), `error` the reason for
    # could_not_rebuild, in words a user can read.
    Result = Struct.new(:mode, :name, :base, :label, :tracking_currency, :level, :fund, :commitment, :end_date,
                        :calc, :owner, :rebuilt, :stored, :cash_flows, :error, keyword_init: true) do
      def rebuilt? = %i[rebuilt rebuilt_matches rebuilt_differs].include?(mode)
      def matches? = mode == :rebuilt_matches
    end

    # Remembers FundPortfolioCalcs#total_investment_costs_cents for the life of one calculator
    module RememberedCost
      def total_investment_costs_cents
        @total_investment_costs_cents ||= super
      end
    end

    # The stored name without its label or tracking suffix → what the calculator is asked
    BASES = {
      "XIRR" => :xirr, "MOIC" => :moic, "RVPI" => :rvpi, "DPI" => :dpi, "TVPI" => :tvpi,
      "Paid In to Committed Capital" => :pic, "Portfolio Value to Cost" => :value_to_cost,
      "Gross Portfolio IRR" => :gross_irr
    }.freeze

    # RatioFormula#ratio → the stored base name it adjusts (PIC is how a formula names Paid In to Committed Capital)
    FORMULA_RATIO_BASE = { "PIC" => "Paid In to Committed Capital" }.freeze

    # An IRR is compared at the 2 dp it is shown at; the other ratios within this
    MULTIPLE_TOLERANCE = BigDecimal("0.0005")
    IRR_KINDS = %i[xirr gross_irr moic].freeze

    # Ratios CapHive only works out for the fund as a whole (fund_ratios_job.rb: MOIC and the calc_only_fund block)
    FUND_ONLY = %i[moic pic value_to_cost gross_irr].freeze

    # The IRR service not answering: the engine does not rescue it, a ratio run would fail the same way
    SERVICE_ERRORS = [Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, SocketError, Timeout::Error,
                      Net::OpenTimeout, Net::ReadTimeout, HTTParty::Error, JSON::ParserError].freeze

    SERVICE_DOWN = "the IRR service did not answer"

    class << self
      # Runs the block so that nothing it does stays in the database: the one write a read can make is the derived
      # exchange rate FxRateResolver stores. The fund-ratio job's two caches are scoped inside, so an answer cached
      # for a derived rate that is then rolled back (its row id would dangle) never outlives it.
      # @return [Object] the block's value
      def read_only
        value = nil
        # One calculator per (fund, folio, date) for the block, as the job shares one across its ratios: its
        # holdings, valuations and payment sums are worked out once, not once per ratio asked
        outer = Thread.current[:ratio_rebuild_calcs]
        Thread.current[:ratio_rebuild_calcs] ||= {}
        ActiveRecord::Base.transaction(requires_new: true) do
          # The SQL query cache for the block: the same question asked twice (the calculator's own read of an entry or
          # of the ratio formulas, and ours for its record) is one trip to the database, not two. A write (a derived
          # rate) clears it, so nothing stale outlives the rollback.
          ActiveRecord::Base.cache do
            FxRateResolver.with_cache do
              PriceResolver.with_cache do
                value = yield
              end
            end
          end
          raise ActiveRecord::Rollback
        end
        value
      ensure
        Thread.current[:ratio_rebuild_calcs] = outer
      end

      # The calculator FundRatiosJob would use, shared inside a read_only block
      # @return [Array(Object, Object)] calculator, owner
      def calculator(fund, commitment, end_date)
        memo = Thread.current[:ratio_rebuild_calcs]
        key = [fund.id, commitment&.id, end_date.to_date]
        return memo[key] ||= build_calculator(fund, commitment, end_date) if memo

        build_calculator(fund, commitment, end_date)
      end

      # The engine's calculator, with one reader remembered: Portfolio Value to Cost's cost of the holdings still held
      # re-reads every holding (`as_of` each: ~11 queries a holding), and the working asks for the same figure the
      # ratio was just worked out from. Remembering it on THIS instance changes no value, only how often it is read
      # (no engine code is touched; the instance is thrown away with the block).
      def build_calculator(fund, commitment, end_date)
        calc, owner = FundRatioCalcInitializer.call(fund, commitment, end_date.to_date)
        calc.extend(RememberedCost) if calc.respond_to?(:total_investment_costs_cents)
        [calc, owner]
      end

      # @param ratio [FundRatio] a stored row
      # @return [Result]
      def call(ratio)
        mode = not_rebuilt_mode(ratio)
        return Result.new(mode:, name: ratio.name, fund: ratio.fund, end_date: ratio.end_date, stored: ratio.value) if mode

        # FP-G3: a stored row with no value is "Not defined", not "nothing stored to compare with" (has_row)
        new(fund: ratio.fund, commitment: ratio.capital_commitment, name: ratio.name, end_date: ratio.end_date,
            stored: ratio.value, has_row: true).call
      end

      # E12, E13 — rows CapHive did not compute as a fund ratio run: uploaded, or a scenario / cross-fund run
      # @return [Symbol, nil] :uploaded, :scenario_run, or nil when the row can be rebuilt
      def not_rebuilt_mode(ratio)
        return :uploaded if ratio.import_upload_id.present?

        :scenario_run if ratio.computation_context_type.present? || ratio.fund_id.nil?
      end
    end

    # @param fund [Fund]
    # @param commitment [CapitalCommitment, nil] nil for the fund's own ratio
    # @param name [String] the stored name: "XIRR", "TVPI (EUR)", "Net IRR" (a label)
    # @param end_date [Date]
    # @param stored [Numeric, nil] the stored value to compare with
    # @param has_row [Boolean] a stored row exists, so a nil `stored` means Not defined (FP-G3), not "no row to compare with"
    def initialize(fund:, commitment:, name:, end_date:, stored: nil, has_row: false)
      @has_row = has_row
      @fund = fund
      @commitment = commitment
      @name = name
      @end_date = end_date.to_date
      @stored = stored
    end

    # @return [Result]
    def call
      # E26, E10 — whatever the engine or the IRR service cannot do is an answer, not an error
      build
    rescue *SERVICE_ERRORS => e
      Rails.logger.warn { "RatioRebuild: IRR service: #{e.class}: #{e.message}" }
      failed(SERVICE_DOWN)
    rescue FxRateResolver::MissingRate, RuntimeError => e
      # The engine's own wording: "No valuation found for …", "No exchange rate found for …"
      failed(e.message)
    end

    private

    def build
      # The calculator at the level the ratio is stored at, as the job picks it
      calc, owner = self.class.calculator(@fund, @commitment, @end_date)
      level = level_of(calc)
      parsed = parse(level)
      return failed(parsed) if parsed.is_a?(String)

      base, label, tracking = parsed
      return failed("#{@name} is only worked out for the whole fund, not for one investor") if @commitment && FUND_ONLY.include?(base)

      rebuilt, cash_flows = compute(calc, base, label, tracking)
      Result.new(mode: verdict(base, rebuilt), name: @name, base: base, label: label, tracking_currency: tracking && @fund.tracking_currency,
                 level:, fund: @fund, commitment: @commitment, end_date: @end_date, calc:, rebuilt:, stored: @stored,
                 owner:, cash_flows:, error: nil)
    end

    def level_of(calc)
      case calc
      when FundPortfolioCalcs then :fund
      when InvestorKycCalcs then :kyc
      else :folio
      end
    end

    # "TVPI (EUR)" → [:tvpi, nil, true]; "Net IRR" → [:xirr, "Net IRR", false] when a ratio formula labels it so
    # @return [Array, String] [base, label, tracking] or a reason
    def parse(level)
      stem = @name.to_s
      tracking = false
      suffix = " (#{@fund.tracking_currency})"
      if @fund.has_tracking_currency? && stem.end_with?(suffix)
        stem = stem.delete_suffix(suffix)
        tracking = true
      end
      return [BASES[stem], nil, tracking] if BASES.key?(stem)

      # A labelled ratio is stored under the formula's label; the formula says which ratio it adjusts
      ratios = labelled_ratios(stem, level)
      return "CapHive does not work out a ratio called #{@name}" if ratios.empty?

      base_name = FORMULA_RATIO_BASE.fetch(ratios.first, ratios.first)
      BASES.key?(base_name) ? [BASES[base_name], stem, tracking] : "CapHive does not work out a ratio called #{@name}"
    end

    # The ratios the fund's formulas labelled `label` adjust, those of this level first
    def labelled_ratios(label, level)
      formulas = @fund.ratio_formulas.unscope(:order).where(label:)
      at_level = formulas.where(level: level == :fund ? "Fund" : "Folio").distinct.pluck(:ratio)
      at_level.presence || formulas.distinct.pluck(:ratio)
    end

    # The engine's own call for the ratio, as FundRatiosJob makes it
    # @return [Array] [value, cash_flows or nil]
    def compute(calc, base, label, tracking)
      case base
      # FP-G3: the job's own call, so one-sign flows are Not defined (nil) here as they are when stored
      when :xirr then calc.xirr(return_cash_flows: true, use_tracking_currency: tracking, label:, not_defined_as_nil: true)
      when :moic then calc.moic(return_cash_flows: true, use_tracking_currency: tracking, label:)
      when :gross_irr
        result = calc.gross_portfolio_irr(return_cash_flows: true, use_tracking_currency: tracking, label:)
        [result[:xirr], result[:cash_flows]]
      when :rvpi then [calc.rvpi(use_tracking_currency: tracking, label:), nil]
      when :dpi then [calc.dpi(use_tracking_currency: tracking, label:), nil]
      when :tvpi then [calc.tvpi(use_tracking_currency: tracking, label:), nil]
      when :pic then [calc.paid_in_to_committed_capital(use_tracking_currency: tracking, label:), nil]
      when :value_to_cost then [calc.portfolio_value_to_cost(use_tracking_currency: tracking), nil]
      end
    end

    # E5, E6 — the rebuilt value reproduces the stored one, or it does not
    def verdict(base, rebuilt)
      # Nothing stored to compare with (a lookup by name and date that found no row): the rebuild stands alone
      return :rebuilt if @stored.nil? && !@has_row

      # FP-G3: Not defined (nil) on either side. A row stored as NULL matches a rebuild that is also Not defined; so does
      # an older row stored as 0 (written before NULL existed). Anything else differs.
      if rebuilt.nil? || @stored.nil?
        same = rebuilt.nil? && (@stored.nil? || @stored.to_d.zero?)
        return same ? :rebuilt_matches : :rebuilt_differs
      end

      same = if IRR_KINDS.include?(base)
               rebuilt.to_d.round(2) == @stored.to_d.round(2)
             else
               (rebuilt.to_d - @stored.to_d).abs <= MULTIPLE_TOLERANCE
             end
      same ? :rebuilt_matches : :rebuilt_differs
    end

    def failed(message)
      Result.new(mode: :could_not_rebuild, name: @name, fund: @fund, commitment: @commitment, end_date: @end_date,
                 stored: @stored, error: message)
    end
  end
end
