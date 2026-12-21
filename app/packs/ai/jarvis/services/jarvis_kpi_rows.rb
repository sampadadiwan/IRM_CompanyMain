# frozen_string_literal: true

# What a set of KPI rows says about itself: how many companies have a figure, and which figures are not final. Shared by what the model is
# told (JarvisToolRunner), the table and the stat cards, so that they cannot disagree.
module JarvisKpiRows
  COMPARISON = "compare_portfolio_kpis"
  LIST = "list_portfolio_kpis"
  NOT_APPROVED = "not approved"

  module_function

  # Thirteen rows were read out as thirteen companies reporting; six had a figure, and with a total row it was fourteen
  # @param rows [Array<Hash>] string keys
  # @return [Hash]
  def counts(rows)
    # The total, average or median row, and "7 other companies", are no company's
    own = rows.select { |row| row["portfolio_company_id"] }
    with = own.select { |row| row["value"] }.pluck("portfolio_company_id").uniq.size
    { "companies_with_a_figure" => with, "companies_without_one" => own.pluck("portfolio_company_id").uniq.size - with }
  end

  # @return [Boolean] the total, average or median across the companies, or the row that names the rest
  def combined?(entry, row) = entry["tool"] == COMPARISON && row["portfolio_company_id"].nil?

  def unapproved?(row) = row["status"] == "unapproved"

  # @return [Boolean] whether a table of these rows has to show which are approved
  def mixed?(rows) = rows.any? { |row| unapproved?(row) }
end
