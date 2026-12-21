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

  MAX_LOSSES = 12

  # What was in the rows and still went unsaid (spoken test, Dec 21, 2026): a total of five companies given as the portfolio's, and a company
  # whose loss is in EBITDA because it reports no PAT
  # @param rows [Array<Hash>] string keys
  # @return [Hash] only what there is: "say_with_the_total", "below_zero"
  def worth_saying(rows)
    combined = rows.rfind { |row| row["portfolio_company_id"].nil? && row["value"] }
    # Each company's newest figure of each KPI: its rows run oldest first
    newest = rows.select { |row| row["portfolio_company_id"] && row["value"] }.index_by { |row| row.values_at("portfolio_company_id", "name") }.values
    losses = newest.select { |row| row["value"].to_d.negative? && !row["unit_doubtful"] }
    { "say_with_the_total" => (["#{combined['portfolio_company']}.", combined["note"]].compact.join(" ") if combined),
      "below_zero" => losses.first(MAX_LOSSES).map { |row| "#{row['portfolio_company']}: #{row['name']} #{[row['value'], row['unit']].compact.join(' ')}" }.presence }.compact
  end

  # @return [Boolean] the total, average or median across the companies, or the row that names the rest
  def combined?(entry, row) = entry["tool"] == COMPARISON && row["portfolio_company_id"].nil?

  def unapproved?(row) = row["status"] == "unapproved"

  # @return [Boolean] whether a table of these rows has to show which are approved
  def mixed?(rows) = rows.any? { |row| unapproved?(row) }
end
