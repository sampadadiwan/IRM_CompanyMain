module AccountEntryAllocation
  # Corrects stored tracking amounts that were copied from another entry instead of being converted: the
  # splits of a fund-level entry (AllocateAccountEntry...) and a feeder's copies of its master fund's entries
  # (AllocateMasterFundAccountEntry...). TrackingCurrencyJob never corrects them because they are not 0.
  #
  # Only generated entries of those formulas are touched, never uploaded ones (whose tracking amount may have
  # been uploaded too), and only tracking_amount_cents is written. Running it twice changes nothing more.
  # Thin rake wrapper: allocation:repair_tracking_amounts.
  #
  # Worked examples R1-R3 - docs/modules/allocation/tracking_amounts_in_run_design.md
  class TrackingAmountRepair
    COPYING_RULES = "fund_formulas.rule_type LIKE 'AllocateAccountEntry%' OR " \
                    "fund_formulas.rule_type LIKE 'AllocateMasterFundAccountEntry%'".freeze
    # Stored amounts are rounded to 0.01 of a cent; anything beyond that is a real difference
    TOLERANCE = 0.011

    def initialize(fund, out: $stdout)
      @fund = fund
      @out = out
    end

    # @return [Integer] entries wrong (dry run) or corrected
    def call(execute:)
      # R3 - tracking currency switched off for the entity, or none on the fund: nothing to do
      return say("tracking currency is not turned on for this fund, nothing to do", 0) unless TrackingAmounts.applicable?(@fund)

      total = copied_entries.distinct.pluck(:reporting_date).sort.sum { |date| repair_date(date, execute) }
      say("#{execute ? 'corrected' : 'DRY RUN (EXECUTE=1 to write), wrong'}: #{total}", total)
    end

    private

    def copied_entries
      @copied_entries ||= AccountEntry.where(fund_id: @fund.id, generated: true, deleted_at: nil, fund_formula_id: formula_ids)
                                      .where.not(tracking_amount_cents: 0)
    end

    # Plucked, so each UPDATE filters account_entries alone and uses its fund/date/formula index
    def formula_ids
      @fund.fund_formulas.where(COPYING_RULES).ids
    end

    # One date at a time: one rate, one partition, short locks
    def repair_date(date, execute)
      rate = @fund.get_exchange_rate(@fund.currency, @fund.tracking_currency, date)&.rate
      return say("#{date}: no exchange rate, left alone", 0) unless rate

      on_date = copied_entries.where(reporting_date: date)
      money = wrong(on_date.where.not("name LIKE ?", "%Percentage%"), rate)
      percentages = wrong(on_date.where("name LIKE ?", "%Percentage%"), 1)
      [[money, rate], [percentages, 1]].sum do |scope, multiplier|
        count, stored, right = scope.pick(Arel.sql("COUNT(*)"), Arel.sql("SUM(tracking_amount_cents)"), Arel.sql("SUM(amount_cents)"))
        next 0 if count.zero?

        amounts = { cur: @fund.tracking_currency, old: stored.to_d / 100, new: right.to_d * multiplier / 100 }
        say(format("%<date>s: %<count>d entries, %<cur>s %<old>.2f -> %<new>.2f", date:, count:, **amounts), count)
        scope.update_all(["tracking_amount_cents = amount_cents * ?", multiplier]) if execute
        count
      end
    end

    def wrong(scope, multiplier)
      scope.where("ABS(tracking_amount_cents - amount_cents * ?) > ?", multiplier, TOLERANCE)
    end

    def say(message, result)
      @out.puts("[fund #{@fund.id}] #{message}")
      result
    end
  end
end
