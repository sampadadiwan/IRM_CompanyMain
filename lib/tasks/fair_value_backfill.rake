# lib/tasks/fair_value_backfill.rake
#
# Records the fair-value working (fmv_as_of, fmv_exchange_rate_id, fmv_exchange_rate) on held buys that were
# computed before B4 started storing it, so the holding page stops saying "Older buys: N held buys computed
# before the date and rate were stored. Recompute to record them."
#
#   bin/rails "fair_value:backfill"                       # DRY RUN (default): recompute in memory, report, rolled back
#   EXECUTE=1 bin/rails "fair_value:backfill"             # recompute and save, firm by firm
#   ENTITY_ID=12 bin/rails "fair_value:backfill"          # one firm only
#   FUND_ID=34 bin/rails "fair_value:backfill"            # one fund only
#   LIMIT=200 bin/rails "fair_value:backfill"             # first 200 buys per firm (a trial; combine with EXECUTE=1)
#   EXAMPLES=20 bin/rails "fair_value:backfill"           # example rows printed per changed column (default 10)
#
# WHY THIS EXISTS
#   B4 (ef406ee69f) stores the date, rate row and rate behind each buy's fair value on every recompute. Buys that
#   existed before it keep those columns blank until something recomputes them (a price or rate reaching its date,
#   or the Recompute fair value button). This task does that recompute for all of them in one controlled pass
#   instead of waiting for them one by one. It reuses FairValueRecomputer (PortfolioInvestmentUpdate), the same
#   path as RecomputeHoldingFairValueJob / FairValueDueJob, so no fair-value maths lives here.
#
# WHAT CHANGES
#   A recompute stores what Recompute fair value gives TODAY, so figures move for buys whose stored values are stale
#   (a future-dated price that has since taken effect, an in-place rate edit, a corrected valuation link, the
#   price-effect split, quantity as of date). The dry run lists every column that would change, how many buys, the
#   net money delta for fmv / unrealized gain / cost, and example rows. READ IT BEFORE EXECUTE=1.
#
# WHICH BUYS
#   Exactly the ones the holding page counts as "Older buys" (aggregate_portfolio_investments/_show.html.erb):
#   buys with net_quantity > 0 (still held), fmv_as_of NULL and a valuation_id. Sells are never selected (they keep
#   NULLs by design). Buys with no valuation_id at all are not in that count and are left to the normal recompute.
#   Buys whose fund is deleted are skipped and counted separately (skipped_no_fund), so a rerun can reach 0.
#
# SAFETY
#   - Dry run is the default and writes nothing: each firm runs in a transaction that is rolled back (the in-memory
#     recompute can create or update derived exchange_rates rows through FxRateResolver; those roll back too), and the
#     save step is never called. The end of the report shows the exchange_rates row count before and after.
#   - Every write goes through write_batch, which the dry run never calls. EXECUTE=1 saves through FairValueRecomputer,
#     so callbacks, counter caches and the aggregate recompute run as a normal recompute would (audits exclude the
#     fair-value working columns, but the amount / net amount columns ARE audited: a buy whose amount changes writes one audit row). Chewy runs on the :sidekiq strategy, as the recompute jobs.
#   - Firm by firm, batches of 1,000 by id, no global lock, no long transaction in EXECUTE (the dry run holds one transaction per firm, so run it off peak). One buy's failure is logged and
#     skipped. A firm that raises (including ActiveRecord::Deadlocked from FairValueRecomputer) aborts that firm
#     only: it is logged, listed at the end, and the next firm runs. Resumable: a rerun selects only buys still NULL.
#
# WHERE TO RUN IT
#   On an app box, after the 9.3.25 deploy has finished (migrations applied). IN and US separately (independent
#   environments). Off peak and away from 00:20 IST (FairValueDueJob) and TrackingCurrencyJob. Do a LIMIT= trial
#   first, then the dry run in full, read it, then EXECUTE=1. Check the "Older buys" line on a holding afterwards.
namespace :fair_value do
  desc "Backfill fair-value working on held buys that predate it (dry run unless EXECUTE=1; ENTITY_ID, FUND_ID, LIMIT, EXAMPLES)"
  task backfill: :environment do
    execute = ENV["EXECUTE"] == "1"
    limit = ENV["LIMIT"].presence&.to_i
    max_examples = (ENV["EXAMPLES"].presence || 10).to_i
    # Written by the recompute alongside the working; not "changes" worth reporting
    ignored_columns = %w[updated_at fmv_as_of fmv_exchange_rate fmv_exchange_rate_id]
    # Columns whose net money delta is printed
    money_columns = %w[fmv_cents unrealized_gain_cents cost_of_remaining_cents instrument_currency_fmv_cents instrument_currency_unrealized_gain_cents]

    # The "Older buys" definition, verbatim from the holding page, narrowed by the optional env vars
    all_older = PortfolioInvestment.buys.where("portfolio_investments.net_quantity > 0")
                                   .where(fmv_as_of: nil).where.not(valuation_id: nil)
    all_older = all_older.where(entity_id: ENV["ENTITY_ID"]) if ENV["ENTITY_ID"].present?
    all_older = all_older.where(fund_id: ENV["FUND_ID"]) if ENV["FUND_ID"].present?
    # Buys of a deleted fund can never be recomputed: leave them out (counted below) so a rerun reaches 0
    base = all_older.where(fund_id: Fund.select(:id))

    # The single place a write happens. The dry run never reaches it.
    write_batch = lambda do |scope, label|
      FairValueRecomputer.call(scope, label:)
    end

    totals = Hash.new(0)
    column_counts = Hash.new(0)
    column_examples = Hash.new { |h, k| h[k] = [] }
    money_deltas = Hash.new(0)
    invalid_examples = []
    error_examples = []
    failed_firms = []
    puts "fair_value:backfill #{execute ? 'EXECUTE' : 'DRY RUN (nothing is saved)'}#{" LIMIT=#{limit}" if limit}"
    exchange_rates_before = ExchangeRate.unscoped.count

    entity_ids = all_older.unscope(:order).distinct.pluck(:entity_id).sort
    entity_ids.each do |entity_id|
      firm = Hash.new(0)
      name = Entity.with_deleted.where(id: entity_id).pick(:name)
      begin
        scope = base.where(entity_id:)
        # LIMIT narrows to the first N ids of the firm (a trial)
        scope = PortfolioInvestment.where(id: scope.unscope(:order).order(:id).limit(limit).pluck(:id)) if limit
        firm[:buys] = scope.count
        firm[:skipped_no_fund] = all_older.where(entity_id:).count - base.where(entity_id:).count

        if execute
          # Same path as a normal recompute; Chewy as the recompute jobs use it
          result = Chewy.strategy(:sidekiq) { write_batch.call(scope, "fair_value:backfill entity #{entity_id}") }
          firm[:saved] = result.recomputed
          firm[:failed] = result.failed
          puts "  first error: #{result.first_error}" if result.first_error
          firm[:remaining] = base.where(entity_id:).count
        else
          # In memory only, inside a transaction that is always rolled back: the recompute steps of
          # PortfolioInvestmentUpdate up to, and not including, save. FxRateResolver may store derived rate rows.
          action = PortfolioInvestmentAction.new
          ActiveRecord::Base.transaction do
            FxRateResolver.with_cache do
              PortfolioInvestment.find_each_with_buy_quantities(scope) do |pi|
                begin
                  action.set_valuation({}, portfolio_investment: pi)
                  pi.compute_amount_cents
                  pi.compute_all_numbers
                  pi.compute_quantity_as_of_date
                rescue ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout
                  # MySQL already rolled the transaction back; carrying on would let later derived-rate writes persist
                  raise
                rescue StandardError => e
                  # e.g. a missing exchange rate raises: EXECUTE would count this buy as failed
                  firm[:errors] += 1
                  error_examples << "PI #{pi.id} (entity #{entity_id}): raised #{e.class}: #{e.message.truncate(100)}"
                  next
                end
                # Every column EXECUTE would change (money columns to the cent, as a recompute rounds)
                pi.changes.except(*ignored_columns).each do |column, (old_value, new_value)|
                  next if old_value.is_a?(Numeric) && new_value.is_a?(Numeric) && (old_value.to_d - new_value.to_d).abs < 0.01

                  firm[:"changed_#{column}"] += 1
                  column_counts[column] += 1
                  column_examples[column] << "PI #{pi.id} (entity #{entity_id}) #{column}: #{old_value.inspect} -> #{new_value.inspect}"
                  next unless money_columns.include?(column) && old_value.is_a?(Numeric) && new_value.is_a?(Numeric)

                  # Fund columns are in the fund's currency, instrument_currency_* in the instrument's
                  currency = column.start_with?("instrument_currency_") ? pi.investment_instrument&.currency : pi.fund&.currency
                  money_deltas[[column, currency]] += new_value.to_d - old_value.to_d
                end
                # EXECUTE would fail to save an invalid buy
                unless pi.valid?
                  firm[:invalid] += 1
                  detail = pi.errors.full_messages.to_sentence.truncate(120)
                  # "Documents is invalid" hides which document and why: name them
                  bad_docs = pi.documents.reject(&:valid?).first(3).map { |d| "document #{d.id}: #{d.errors.full_messages.to_sentence.truncate(100)}" }
                  invalid_examples << "PI #{pi.id} (entity #{entity_id}): #{detail}#{" [#{bad_docs.join('; ')}]" if bad_docs.any?}"
                end
                # No fmv_as_of after the recompute: no price the fund accepts is dated on or before today (all dated later, or only from a source the fund does not accept)
                firm[:no_accepted_price_on_or_before_today] += 1 unless pi.fmv_as_of
              end
            end
            raise ActiveRecord::Rollback
          end
        end
      rescue StandardError => e
        # One firm failing (incl. ActiveRecord::Deadlocked) must not stop the others; a rerun resumes
        failed_firms << "#{entity_id} (#{e.class}: #{e.message.truncate(120)})"
        puts "Entity #{entity_id} #{name.inspect}: ABORTED #{e.class}: #{e.message.truncate(160)}"
        next
      end

      puts "Entity #{entity_id} #{name.inspect}: #{firm.map { |k, v| "#{k}=#{v}" }.join(', ')}"
      firm.each { |k, v| totals[k] += v }
    end

    puts "TOTAL: #{totals.map { |k, v| "#{k}=#{v}" }.join(', ').presence || 'nothing to backfill'}"
    unless execute
      puts "Columns EXECUTE would change (buys per column):"
      column_counts.sort_by { |_, v| -v }.each { |column, count| puts "  #{column}: #{count}" }
      puts "Net money deltas (new minus old, cents, per currency):"
      money_deltas.sort_by { |(column, currency), _| [column, currency.to_s] }.each { |(column, currency), delta| puts "  #{column} #{currency}: #{delta.to_f}" }
      puts "Examples (up to #{max_examples} per column):"
      column_examples.each_value { |lines| lines.first(max_examples).each { |line| puts "  #{line}" } }
      puts "Would fail validation (#{invalid_examples.size}):" if invalid_examples.any?
      invalid_examples.first(max_examples).each { |line| puts "  #{line}" }
      puts "Would raise, counted as failed (#{error_examples.size}):" if error_examples.any?
      error_examples.first(max_examples).each { |line| puts "  #{line}" }
      puts "exchange_rates rows before=#{exchange_rates_before} after=#{ExchangeRate.unscoped.count} (must be equal)"
      puts "Dry run only. Re-run with EXECUTE=1 to save."
    end
    puts "FIRMS ABORTED (re-run to resume): #{failed_firms.join('; ')}" if failed_firms.any?
  end
end
