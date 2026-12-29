class CapitalCommitmentDf < ApplicationDataframe
  # Everything a grouped Commitments list reads: the group fields the screen offers (_group_filter.html.erb) and the amounts to total.
  # Named one by one, because investor_kycs and funds have amount columns with the same names: loading all three tables made the
  # fund's own totals take the place of each commitment's
  GROUPING_COLUMNS = [
    "funds.name AS fund_name",
    "funds.tag_list",
    "investor_kycs.full_name",
    "investor_kycs.kyc_type",
    "capital_commitments.investor_name",
    "capital_commitments.unit_type",
    "capital_commitments.folio_currency",
    "capital_commitments.fund_close",
    "capital_commitments.committed_amount_cents",
    "capital_commitments.collected_amount_cents",
    "capital_commitments.distribution_amount_cents",
    "capital_commitments.call_amount_cents"
  ].freeze

  def df(capital_commitments, _current_user, params)
    # The list's includes are for its rows; a total needs none of them. A commitment without a KYC still counts (left join), so the
    # total is the list's
    sql = capital_commitments.except(:includes, :order).joins(:fund).left_joins(:investor_kyc).select(*GROUPING_COLUMNS).to_sql
    # Create the dataframe and return it
    super(sql, params)
  end

  # This is called by the ApplicationDataframe class to enhance the dataframe
  def enhance_df(dataframe)
    # Create an amount column by dividing 'amount_cents' by 100 and rounding to 2 decimal places
    dataframe.with_columns([
                             (Polars.col("committed_amount_cents").cast(Polars::Float64) / 100).alias("committed_amount"),
                             (Polars.col("collected_amount_cents").cast(Polars::Float64) / 100).alias("collected_amount"),
                             (Polars.col("distribution_amount_cents").cast(Polars::Float64) / 100).alias("distribution_amount"),
                             (Polars.col("call_amount_cents").cast(Polars::Float64) / 100).alias("call_amount")
                           ])
  end
end
