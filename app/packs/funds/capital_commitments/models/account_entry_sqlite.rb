class AccountEntrySqlite < ApplicationRecordSqlite
  self.table_name = 'account_entries'
  self.primary_key = :id
  attr_accessor :skip_cf_before_save

  include AccountEntryShared

  belongs_to :capital_commitment, optional: true, class_name: 'CapitalCommitmentSqlite'
  belongs_to :investor, optional: true, class_name: 'InvestorSqlite'
  belongs_to :parent, polymorphic: true, optional: true
  belongs_to :fund_formula, optional: true
  belongs_to :exchange_rate, class_name: 'ExchangeRateSqlite', optional: true

  scope :for_parent_account_entries, lambda {
    joins("INNER JOIN account_entries AS parent_account_entries ON account_entries.parent_id = parent_account_entries.id AND account_entries.parent_type in ('AccountEntrySqlite', 'AccountEntry')")
  }

  # insert_all bypasses AR callbacks, so we validate here before any batch write reaches SQLite.
  # MySQL cannot represent NaN/Infinity in numeric columns (it parses "NaN" as a column name),
  # so catching it here — with formula/commitment context — is far more actionable than the
  # cryptic "Unknown column 'NaN' in 'field list'" raised during migration to primary DB.
  FINITE_CHECKED_COLUMNS = %w[amount_cents folio_amount_cents].freeze

  def self.insert_all(attributes, **kwargs)
    Array(attributes).each_with_index do |attrs, idx|
      FINITE_CHECKED_COLUMNS.each do |col|
        value = attrs[col] || attrs[col.to_sym]
        next unless value.respond_to?(:finite?) && !value.finite?

        kind = if value.nan?
                 "NaN"
               else
                 (value.positive? ? "Infinity" : "-Infinity")
               end
        context = "fund_formula_id=#{attrs['fund_formula_id']}, " \
                  "capital_commitment_id=#{attrs['capital_commitment_id']}, " \
                  "name=#{attrs['name']}"
        raise ZeroDivisionError,
              "#{kind} in '#{col}' (row #{idx}) — likely divide-by-zero in formula. #{context}"
      end
    end
    # Every scratch database shares ApplicationRecordSqlite's one schema cache, and that pool sits on an empty
    # in-memory database: a lookup of account_entries made while no scratch database was swapped in caches
    # "no such table", after which Rails' insert_all finds no primary key and raises "No unique index found
    # for id" for the rest of the process. Re-read this table's schema from the scratch database being written
    # (one cheap read per batch of up to 10,000 rows).
    # X1 - features/funds/ledger/allocation_scratch_schema_cache.feature
    connection_pool.schema_cache.clear_data_source_cache!(table_name)
    super
  end

  def to_s
    # reporting_date is nil on the unsaved zero placeholder get_account_entry_or_zero returns when no entry
    # exists; I18n.l(nil) raised, which FundFormula#parse_statement logged as a failed expression.
    # With a date the string is unchanged.
    reporting_date ? "#{name} #{I18n.l(reporting_date)}" : name.to_s
  end
end
