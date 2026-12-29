module AccountEntryAllocation
  ############################################################
  # 12. AllocateMasterFundAccountEntries Operation
  ############################################################
  # The AllocateMasterFundAccountEntries class is responsible for allocating master fund account entries
  # based on exchange rates and fund formulas. It inherits from AllocationBaseOperation and defines two
  # main steps: get_exchange_rate and allocate_master_fund_account_entries.
  #
  # Steps:
  # 1. get_exchange_rate: Retrieves the exchange rate between the master fund's currency and the fund's currency.
  #    If no exchange rate is found, it logs an error and raises an exception.
  # 2. allocate_master_fund_account_entries: Allocates account entries for the master fund based on the provided
  #    fund formula, start and end dates, and other parameters. It generates account entries to allocate to the
  #    commitments of the feeder fund and handles any errors that occur during the allocation process.
  #
  # Methods:
  # - get_exchange_rate: Retrieves the exchange rate for the given fund.
  # - allocate_master_fund_account_entries: Allocates master fund account entries based on the fund formula and
  #   other parameters.
  # - generate_account_entry_to_allocate: Generates an account entry to allocate to the commitments of the feeder fund.
  class AllocateMasterFundAccountEntries < AllocationBaseOperation
    step :get_exchange_rate
    step :allocate_master_fund_account_entries

    # EV3 (docs/security/eval_entry_points_fixes.md) — the scope names a formula's meta_data may name. It used to be
    # passed to `.send`, so any method ran (`delete_all` wiped the relation). These are the zero-argument, read-only
    # filters of AccountEntrySqlite (AccountEntryShared + its own for_parent_account_entries); no stored formula
    # named any scope in the production copy (0 of 6,673 fund formulas, 2026-12-06).
    ALLOWED_META_DATA_SCOPES = %w[
      for_portfolio_investments for_aggregate_portfolio_investments for_portfolio_companies for_parent_account_entries
      for_folios fund_entries generated cumulative not_cumulative
    ].freeze

    # EV3 — narrow `relation` by the scope the formula's meta_data names, only when it is on the allow-list
    def self.apply_meta_data_scope(relation, fund_formula)
      scope_name = fund_formula.meta_data_hash["scope"].to_s.strip
      # EV3-X1 — a name outside the allow-list stops the run before anything is read or written
      raise "FundFormula #{fund_formula.id}: scope #{scope_name} is not allowed" unless ALLOWED_META_DATA_SCOPES.include?(scope_name)

      # EV3-H1 — an allowed scope narrows the relation as before
      relation.public_send(scope_name)
    end

    def get_exchange_rate(ctx, fund:, end_date:, **)
      if fund.master_fund.currency != fund.currency
        ctx[:exchange_rates_cache] ||= {}
        cache_key = "#{fund.master_fund.currency}_#{fund.currency}_#{end_date}"

        exchange_rate = ctx[:exchange_rates_cache][cache_key]

        if exchange_rate.nil?
          # The feeder fund's accepted sources decide the rate (FxRateResolver) — openspec
          # fund-market-data, apply note A4
          exchange_rate = FxRateResolver.lookup(entity_id: fund.entity_id, from: fund.master_fund.currency,
                                                to: fund.currency, as_of: end_date,
                                                policy: SourcePolicy.for(Fund.find(fund.id)))&.row

          if exchange_rate.blank?
            msg = "No exchange rate found for #{fund.master_fund.currency} to #{fund.currency}"
            ctx[:error] = msg
            Rails.logger.error { msg }
            raise msg
          end

          ctx[:exchange_rates_cache][cache_key] = exchange_rate
        end

        ctx[:exchange_rate] = exchange_rate
      end
      true
    end

    def allocate_master_fund_account_entries(ctx, fund:, fund_formula:, start_date:, end_date:, name_or_entry_type:, grouped:, **)
      commitment_cache = ctx[:commitment_cache]
      sample        = ctx[:sample]
      user_id       = ctx[:user_id]

      Rails.logger.debug { "allocate_master_fund_account_entries #{fund_formula.name}" } unless Rails.env.production?

      # We need only the master_fund account entries of the commitments associated with the feeder fund, so inner join
      feeder_fund_commitments_ids = CapitalCommitmentSqlite.where(fund_id: fund.master_fund_id, feeder_fund_id: fund.id).pluck(:id)

      ctx[:master_fund_account_entries] ||= AccountEntrySqlite.not_cumulative.where(fund_id: fund.master_fund_id, capital_commitment_id: feeder_fund_commitments_ids).where(reporting_date: start_date..end_date)

      master_fund_account_entries = ctx[:master_fund_account_entries]

      already_filtered = false

      if fund_formula.meta_data_hash.present?
        if fund_formula.meta_data_hash["name"]&.strip.present?
          # If the formula has a specific name in meta_data_hash, we need to filter by that name instead of the default name or entry_type
          master_fund_account_entries = master_fund_account_entries.where(name: fund_formula.meta_data_hash["name"].strip)
          already_filtered = true
        elsif fund_formula.meta_data_hash["entry_type"]&.strip.present?
          # If the formula has a specific entry_type in meta_data_hash, we need to filter by that entry_type instead of the default name or entry_type
          master_fund_account_entries = master_fund_account_entries.where(entry_type: fund_formula.meta_data_hash["entry_type"].strip)
          already_filtered = true
        end
      end

      # only filter if not already filtered
      unless already_filtered
        if name_or_entry_type == "name"
          # Filter by name if name_or_entry_type is "name"
          master_fund_account_entries = master_fund_account_entries.where(name: fund_formula.name)
        elsif name_or_entry_type == "entry_type"
          # Filter by entry_type if name_or_entry_type is "entry_type", but the catch is use the fund_formula.name as the value for filtering. Be clear about this.
          master_fund_account_entries = master_fund_account_entries.where(entry_type: fund_formula.name)
        else
          raise "Invalid name_or_entry_type: #{name_or_entry_type}"
        end
      end

      if fund_formula.meta_data_hash.present? && fund_formula.meta_data_hash["scope"]&.strip.present?
        # Apply any specific scope to make the formula efficient. ex for_portfolio_investments (EV3: allow-listed)
        master_fund_account_entries = self.class.apply_meta_data_scope(master_fund_account_entries, fund_formula)
      end

      # This may be used inside the fund formula
      master_fund_account_entries_by_folio = master_fund_account_entries.group_by(&:folio_id).transform_values { |entries| entries.sum(&:amount_cents) }
      exchange_rate = ctx[:exchange_rate]

      Rails.logger.debug { "master_fund_account_entries_by_folio has #{master_fund_account_entries_by_folio.length} entries" } unless Rails.env.production?

      # Pre-load master fund account entries to avoid repeated queries in the loop
      master_fund_account_entries_array = master_fund_account_entries.to_a
      # Formulas and setup_defaults read account_entry.parent for every master entry; load them
      # in one query per parent type instead of one query per entry.
      preload_parents(master_fund_account_entries_array) unless grouped

      # Every master entry is evaluated once per feeder commitment, so the formulas run the same
      # lookups over and over (e.g. the master commitment's latest entry). This loop only reads the
      # scratch DB -- the generated entries are inserted after it -- so the repeats are answered
      # from the query cache, which is emptied again when the loop ends.
      with_scratch_query_cache do
        ctx[:commitments].each.with_index do |capital_commitment, idx|
          Rails.logger.debug { "Processing commitment #{capital_commitment.id} for #{fund_formula.name}" } unless Rails.env.production?
          commitment_cache.computed_fields_cache(capital_commitment, start_date, end_date)

          if grouped
            # In some formulas we need both the master fund and the feeder fund account entries to allocate to the commitments
            master_aggregate_entry = generate_account_entry_to_allocate(fund_formula, start_date, end_date)

            # We need to pass an account_entry into the CreateAccountEntry operation
            feeder_aggregate_entry = master_aggregate_entry
            feeder_aggregate_entry.fund_id = fund.id
            begin
              create_instance_variables(ctx)
              AccountEntryAllocation::CreateAccountEntry.call(ctx.merge(account_entry: feeder_aggregate_entry, capital_commitment: capital_commitment, parent: nil, bdg: binding))
            rescue StandardError => e
              raise "Error in #{fund_formula.name}:#{fund_formula.id} for #{capital_commitment}: #{e.message}"
            end
          else
            # This is the case where we need to allocate the master fund & feeder account entries to the commitments of the feeder fund

            # Loop and process
            master_fund_account_entries_array.each_with_index do |account_entry, aidx|
              # Create a new AccountEntry for the feeder fund.
              feeder_account_entry = account_entry.dup

              parent = account_entry.parent_type == "AccountEntry" || account_entry.parent_type.nil? ? account_entry : account_entry.parent

              # The folio and tracking amounts are the master fund's, not this folio's, so both start at 0.
              # CreateAccountEntry works out the folio amount; TrackingCurrencyJob fills the tracking amount
              # later, and only where it is 0 -- a copied master figure would never be corrected.
              feeder_account_entry.assign_attributes(
                cumulative: false,
                rule_for: fund_formula.rule_for,
                fund_id: fund_formula.fund_id,
                entity_id: fund_formula.entity_id,
                parent: parent,
                folio_amount_cents: 0,
                tracking_amount_cents: 0
              )

              # if the formula has a specific assign_name in meta_data_hash, we need to use that name for the feeder account entry instead of the master account entry name.
              feeder_account_entry.name = fund_formula.meta_data_hash["assign_name"].strip if fund_formula.meta_data_hash.present? && fund_formula.meta_data_hash["assign_name"]&.strip.present?
              feeder_account_entry.entry_type = fund_formula.meta_data_hash["assign_entry_type"].strip if fund_formula.meta_data_hash.present? && fund_formula.meta_data_hash["assign_entry_type"]&.strip.present?

              begin
                Rails.logger.debug { "Processing account entry #{account_entry.id} #{account_entry} for commitment #{capital_commitment.id} in formula #{fund_formula.name}" } unless Rails.env.production?

                create_instance_variables(ctx)
                AccountEntryAllocation::CreateAccountEntry.call(ctx.merge(account_entry: feeder_account_entry, capital_commitment: capital_commitment, parent: parent, bdg: binding))
              rescue StandardError => e
                raise "Error in #{fund_formula.name}:#{fund_formula.id} for #{capital_commitment}: #{e.message}"
              end

              notify("Completed #{ctx[:formula_index] + 1} of #{ctx[:formula_count]}: #{fund_formula.name} : #{idx + 1} commitments, #{aidx + 1} master account entries", :success, user_id) if ((aidx + 1) % 1000).zero? && (aidx + 1) > 1000

              # Push to queue for background loading into the primary DB
              # ctx[:queue] << fund_formula.id
            end
          end

          # Move cache refresh outside the inner loop. CreateAccountEntry updates the cache internally.
          commitment_cache.computed_fields_cache(capital_commitment, start_date, end_date)

          notify("Completed #{ctx[:formula_index] + 1} of #{ctx[:formula_count]}: #{fund_formula.name} : #{idx + 1} commitments", :success, user_id) if ((idx + 1) % 10).zero?
        end
      end

      true
    end

    # Loads the master commitments and the polymorphic parents of the given entries, one query per
    # association (per parent type), instead of one query per entry on first use.
    # Parent types whose class cannot be resolved, or whose primary key is composite (AccountEntry's
    # is [id, reporting_date]), are left to load lazily exactly as before.
    def preload_parents(account_entries)
      # The master fund commitment each entry belongs to (formulas read account_entry.capital_commitment)
      ActiveRecord::Associations::Preloader.new(records: account_entries, associations: :capital_commitment).call

      account_entries.group_by(&:parent_type).each do |parent_type, entries|
        next if parent_type.blank?

        # Only plain single-column primary keys can be loaded by id in one query
        klass = parent_type.safe_constantize
        next unless klass.is_a?(Class) && klass < ActiveRecord::Base && klass.primary_key.is_a?(String)

        ActiveRecord::Associations::Preloader.new(records: entries, associations: :parent).call
      end
    rescue StandardError => e
      # Preloading is only an optimisation; anything it could not load still loads on first use
      Rails.logger.warn { "AllocateMasterFundAccountEntries: parent preload skipped: #{e.message}" }
    end

    # Generates an aggregated account entry for allocation based on the provided fund formula, date range, and exchange rate. We have account_entries in the master fund that are allocated to commitments of the feeder fund. We need to aggregate these account entries and add the feeder fund's account entries to get the total amount to allocate to the commitments.

    # @param fund_formula [FundFormula] The formula containing fund and allocation details.
    # @param start_date [Date] The start date for the account entry allocation period.
    # @param end_date [Date] The end date for the account entry allocation period.
    # @param exchange_rate [ExchangeRate] The exchange rate to convert amounts to the feeder fund's currency.
    # @return [AccountEntry] The aggregated account entry for the specified period and fund formula.
    def generate_account_entry_to_allocate(fund_formula, start_date, end_date)
      # Get the fund and its master fund
      fund = fund_formula.fund
      master_fund = fund.master_fund

      # Fetch all account entries in the master fund allocated to commitments of the feeder fund
      master_fund_account_entries = AccountEntrySqlite.not_cumulative
                                                      .where(fund_id: master_fund.id, account_entries: { name: fund_formula.name })
                                                      .where(reporting_date: start_date..end_date)

      # Create a new AccountEntry object to aggregate the master fund account entries
      master_aggregate_entry = AccountEntrySqlite.new(
        name: fund_formula.name,
        entry_type: fund_formula.entry_type,
        reporting_date: end_date,
        cumulative: false,
        rule_for: fund_formula.rule_for,
        fund_id: master_fund.id,
        entity_id: fund_formula.entity_id
      )

      if master_fund_account_entries.present?
        # Sum the amounts of all account entries in the master fund with this name
        # Convert the amount to the currency of the feeder fund using the exchange rate
        master_aggregate_entry.entry_type = fund_formula.entry_type
        master_aggregate_entry.json_fields = master_fund_account_entries.first.json_fields
        master_aggregate_entry.amount_cents = master_fund_account_entries.sum(:amount_cents)
      else
        # If no account entries are present, set the amount to 0
        master_aggregate_entry.amount_cents = 0
      end

      # Return the aggregated account entry
      master_aggregate_entry
    end
  end
end
