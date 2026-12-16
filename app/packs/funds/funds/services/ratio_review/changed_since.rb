# frozen_string_literal: true

# What changed after a ratio was computed, among the records it reads: the answer to "is it up to date?" when a
# rebuild differs from the stored value (E5, E6).
#
# A stored ratio is a value only; the records behind it are not kept. So what changed is found from the records
# themselves: those dated on or before the ratio's date that were created (added), edited, or deleted (removed) after
# the ratio row was written. A hard-deleted record leaves no trace to find (R2): the mismatch alone is then the answer.
#
# Counts come from one query per kind of record (7 in all); account entries are counted only (CLAUDE.md: COUNT on
# fund_id + name + reporting_date), never loaded. Up to MAX_ITEMS records are named, one more query each, for the
# kinds a user opens from the answer: payments, distribution payments and valuations. Up to 10 queries in all.
#
# Worked examples E5, E6, H26 — docs/modules/ai/support_assistant_plans/fund_performance.md
module RatioReview
  class ChangedSince
    include Formatting

    MAX_ITEMS = 5

    # Account entry names the calculators read as values
    FUND_ENTRIES = ["Cash In Hand", "Net Current Assets", "Estimated Carry"].freeze
    FOLIO_ENTRIES = ["Portfolio FMV", "Cash In Hand", "Net Current Assets", "Estimated Carry"].freeze

    # @param fund [Fund]
    # @param commitment [CapitalCommitment, nil] nil for the fund's own ratio
    # @param end_date [Date] the ratio's date
    # @param computed_at [Time] when the stored ratio was written (its created_at: a run replaces the rows)
    def initialize(fund:, commitment:, end_date:, computed_at:)
      @fund = fund
      @commitment = commitment
      @end_date = end_date.to_date
      @computed_at = computed_at
      # The calculator's own scopes for payments, so a folio's or an investor's folios are read as the ratio read them
      @calc, = FundRatioCalcInitializer.call(fund, commitment, @end_date)
    end

    # @return [Hash] { computed_on:, as_of:, total_changes:, changes: { payments: {...}, ... }, what_to_do: }
    #   `changes` holds only the kinds that changed; each is { count:, added:, edited:, removed:, total:, items:, more: }
    def call
      changes = describe_all
      { computed_on: date(@computed_at), as_of: date(@end_date), total_changes: changes.values.sum { |c| c[:count] },
        changes:, what_to_do: "Press Compute Ratios on the fund's Ratios tab for #{date(@end_date)}" }
    end

    # The kinds whose records have a screen to link to: kind => [scope method, table, date column, link method]
    LISTED = {
      payments: [:payments_scope, "capital_remittance_payments", :payment_date, :remittance_payment_link],
      distribution_payments: [:distribution_payments_scope, "capital_distribution_payments", :payment_date, :distribution_payment_link],
      valuations: [:valuations_scope, "valuations", :valuation_date, :valuation_link]
    }.freeze

    # The records of one kind added, edited or deleted after the ratio was computed, newest first, for the input set
    # list_ratio_inputs `changed_since` (H26). The same filter `describe` counts with.
    # @param kind [Symbol] a key of LISTED
    # @param limit [Integer] rows to return, from the newest
    # @return [Array<Hash>] { kind:, id:, date:, entered:, edited:, view_link: }
    def changed_rows(kind, limit:)
      method, table, date_column, link = LISTED.fetch(kind)
      scope = send(method).unscope(:order)
      paranoid = scope.klass.column_names.include?("deleted_at")
      scope = scope.with_deleted if paranoid && scope.respond_to?(:with_deleted)
      deleted = paranoid ? " OR #{table}.deleted_at > :at" : ""
      rows = scope.where("#{table}.created_at > :at OR #{table}.updated_at > :at#{deleted}", at: @computed_at)
                  .order(Arel.sql("#{table}.created_at DESC, #{table}.id DESC")).limit(limit)
                  .pluck(Arel.sql("#{table}.id"), Arel.sql("#{table}.#{date_column}"), Arel.sql("#{table}.created_at"), Arel.sql("#{table}.updated_at"))
      rows.map do |id, on, created, updated|
        { kind:, id:, date: on, entered: created, edited: (updated if updated > @computed_at && created <= @computed_at),
          view_link: send(link, id) }
      end
    end

    private

    # The kinds, in the order they are listed: [kind, scope, table, options]. A kind that does not apply to this level
    # (valuations and portfolio investments are fund-level only: a folio's value is read from its account entries)
    # is left out. `items` kinds have a screen to link to, so a few of their records are named.
    def kinds
      list = [
        [:payments, payments_scope, "capital_remittance_payments", { date_column: :payment_date, amount: :amount_cents, link: :remittance_payment_link, items: true }],
        [:remittances, remittances_scope, "capital_remittances", { date_column: :remittance_date, amount: :collected_amount_cents, items: false }],
        [:distribution_payments, distribution_payments_scope, "capital_distribution_payments",
         { date_column: :payment_date, amount: :gross_payable_cents, link: :distribution_payment_link, items: true }]
      ]
      unless @commitment
        list << [:valuations, valuations_scope, "valuations", { date_column: :valuation_date, link: :valuation_link, items: true }]
        list << [:portfolio_investments, @fund.portfolio_investments.where(investment_date: ..@end_date), "portfolio_investments",
                 { date_column: :investment_date, items: false }]
      end
      list << [:ratio_formulas, @fund.ratio_formulas, "ratio_formulas", { date_column: nil, items: false }]
      list << [:account_entries, account_entries_scope, "account_entries", { date_column: :reporting_date, items: false }]
      list
    end

    # H26, E5 — remittance payments (what an IRR counts as money in), by payment date. FP-G8: the engine's own scope
    def payments_scope = @calc.irr_remittance_payments

    # The remittances (calls to pay) the paid-in figure reads, cut the way the engine cuts them (FP-G8: the calculator's
    # collected_remittances, so the fund's by payment date and a folio's by the call's remittance date; this used to cut
    # the fund on remittance_date too). A change to an unverified remittance counts (it may be verified next), so the
    # `verified` condition is the one thing taken off. The date cut stays, so at fund level a remittance with no payment
    # date (nothing paid yet: payment_date NULL) is not counted until it has one; a folio's cut is the call's remittance date.
    def remittances_scope = @calc.collected_remittances.unscope(where: :verified)

    # FP-G8: every distribution payment an IRR counts, by payment date (the engine's own scope)
    def distribution_payments_scope = @calc.irr_distribution_payments

    def valuations_scope
      instruments = @fund.aggregate_portfolio_investments.select(:investment_instrument_id)
      Valuation.where(investment_instrument_id: instruments, valuation_date: ..@end_date)
    end

    # COUNT only, on the indexed fund_id + name + reporting_date
    def account_entries_scope
      names = @commitment ? FOLIO_ENTRIES : FUND_ENTRIES
      # FP-G8 / review finding 4: the calculator's own scope for the level (fund entries, the folio's non-cumulative
      # entries, or the non-cumulative entries of ALL the investor's folios at KYC level, where only one folio's were
      # counted before), with fund_id kept for the fund_id + name + reporting_date index
      @calc.value_entry_scope(names).where(fund_id: @fund.id, reporting_date: ..@end_date)
    end

    # Every kind in two queries at most (budget): one UNION ALL of the per-kind counts, and, when some listed kind
    # changed, one UNION ALL naming its first few records. Deleted rows are the "removed" ones: read them too, where
    # the table keeps them (acts_as_paranoid).
    # @return [Hash{Symbol => Hash}] only the kinds that changed
    def describe_all
      prepared = kinds.map do |kind, scope, table, options|
        scope = scope.unscope(:order)
        paranoid = scope.klass.column_names.include?("deleted_at")
        scope = scope.with_deleted if paranoid && scope.respond_to?(:with_deleted)
        [kind, scope, table, options, paranoid]
      end
      counts = count_rows(prepared)
      changed = prepared.select { |kind, *| counts[kind][:count].positive? }
      names = name_rows(changed.select { |_kind, _scope, _table, options, _paranoid| options[:items] && options[:date_column] })
      changed.to_h do |kind, _scope, _table, options, _paranoid|
        result = counts[kind].dup
        result[:total] = money(result.delete(:cents), @fund.currency) if options[:amount]
        result.delete(:cents)
        result.merge!(items_for(kind, names[kind], result[:count], options)) if names.key?(kind)
        [kind, result]
      end
    end

    # One row per kind: [kind, added, edited, removed, added_cents]
    def count_rows(prepared)
      sql = prepared.map do |kind, scope, table, options, paranoid|
        live = paranoid ? "#{table}.deleted_at IS NULL" : "1 = 1"
        exprs = [
          "COUNT(CASE WHEN #{table}.created_at > :at AND #{live} THEN 1 END)",
          "COUNT(CASE WHEN #{table}.created_at <= :at AND #{table}.updated_at > :at AND #{live} THEN 1 END)",
          paranoid ? "COUNT(CASE WHEN #{table}.deleted_at > :at THEN 1 END)" : "0",
          # The money the added records carry, summed in the same pass
          options[:amount] ? "COALESCE(SUM(CASE WHEN #{table}.created_at > :at AND #{live} THEN #{table}.#{options[:amount]} ELSE 0 END), 0)" : "0"
        ].map { |expr| ActiveRecord::Base.sanitize_sql_array([expr, { at: @computed_at }]) }
        scope.select(Arel.sql("#{ActiveRecord::Base.connection.quote(kind.to_s)} AS kind"), *exprs.each_with_index.map { |expr, i| Arel.sql("#{expr} AS c#{i}") }).to_sql
      end.join(" UNION ALL ")
      ActiveRecord::Base.connection.select_rows(sql).to_h do |kind, added, edited, removed, cents|
        [kind.to_sym, { count: added + edited + removed, added:, edited:, removed:, cents: }]
      end
    end

    # The first few changed records of the listed kinds, newest first: { kind => [[id, date, created, updated], ...] }
    def name_rows(listed)
      return {} if listed.empty?

      sql = listed.map do |kind, scope, table, options, paranoid|
        deleted = paranoid ? " OR #{table}.deleted_at > :at" : ""
        changed = scope.where("#{table}.created_at > :at OR #{table}.updated_at > :at#{deleted}", at: @computed_at)
        inner = changed.order(Arel.sql("#{table}.created_at DESC, #{table}.id DESC")).limit(MAX_ITEMS)
                       .select(Arel.sql("#{ActiveRecord::Base.connection.quote(kind.to_s)} AS kind"), Arel.sql("#{table}.id AS rid"),
                               Arel.sql("#{table}.#{options[:date_column]} AS rdate"), Arel.sql("#{table}.created_at AS rcreated"), Arel.sql("#{table}.updated_at AS rupdated"))
        "SELECT * FROM (#{inner.to_sql}) AS named_#{kind}"
      end.join(" UNION ALL ")
      # select_all (not select_rows) so the timestamps come back typed, as pluck read them
      ActiveRecord::Base.connection.select_all(sql).cast_values.group_by(&:first).transform_keys(&:to_sym)
    end

    # The first few changed records, named with their dates and links
    def items_for(_kind, rows, count, options)
      list = rows.map do |_kind, id, on, created, updated|
        created, updated = [created, updated].map { |stamp| stamp.is_a?(String) ? Time.zone.parse(stamp) : stamp }
        item = { date: date(on), entered: date(created), edited: (date(updated) if updated > @computed_at && created <= @computed_at) }.compact
        item[:view_link] = send(options[:link], id) if options[:link]
        item
      end
      { items: list, more: [count - rows.size, 0].max }
    end
  end
end
