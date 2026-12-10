class AccountEntryDf < ApplicationDataframe
  # Everything a grouped Account Entries list reads, named as the dataframe columns it used to have
  GROUPING_COLUMNS = [
    "account_entries.entry_type",
    "account_entries.amount_cents",
    "capital_commitments.unit_type",
    "funds.name AS fund_name",
    "account_entries.name AS account_entry_name"
  ].freeze

  def df(account_entries, _current_user, params)
    # The account entries DF. Same joins as always (so the same rows: the inner join to
    # capital_commitments still leaves out fund-level entries), but only the columns a grouping reads
    # (AEF-G1): the group fields the screen offers (_group_filter.html.erb: entry_type, unit_type,
    # fund_name, account_entry_name) and amount_cents for the amount total (enhance_df). It used to
    # load every column of all three tables, account_entries' ~1 KB explanation included, into Polars.
    sql = account_entries.joins(:capital_commitment, :fund).select(*GROUPING_COLUMNS).to_sql
    # Create the dataframe and return it
    super(sql, params)
  end

  # This is called by the ApplicationDataframe class to enhance the dataframe
  def enhance_df(dataframe)
    # Create an amount column by dividing 'amount_cents' by 100 and rounding to 2 decimal places
    dataframe.with_columns([
                             (Polars.col("amount_cents").cast(Polars::Float64) / 100).alias("amount")
                           ])
  end
end
