# frozen_string_literal: true

# Says when a total of account entries adds the same money more than once.
#
# The same money is in the ledger several times: a run's quarterly amount and the running total it adds to, a fund's total and its folios'
# shares, a bill ("Fund Expense") and the investors' shares of it ("Expense"). Fund I's fee came back as 18.69 crore for 1.46, with no word of
# it (Dec 27, 2026).
module MixedEntries
  Kind = Struct.new(:name, :cumulative, :funds_own, :type)
  RUNNING_NAME = /to date\b|\bytd\b|since inception/i
  CHECKS = [
    [->(kinds) { kinds.map(&:cumulative).uniq.many? }, "running totals (cumulative) with the amounts they add up: use scope not_cumulative, or cumulative_eq"],
    [->(kinds) { kinds.map(&:funds_own).uniq.many? }, "the fund's own entries with its folios' entries: use folio_id_null (the fund's own) or folio_id_not_null (the folios')"],
    [->(kinds) { (["Fund Expense", "Expense"] - kinds.map(&:type)).empty? }, "the fund's bills (Fund Expense) with the investors' shares of them (Expense): use entry_type_eq for one of the two"],
    [->(kinds) { kinds.partition { |kind| to_date?(kind) }.all?(&:any?) }, "totals to date, which are not marked as running totals, with the amounts of one period: use name_eq for one name"]
  ].freeze

  module_function

  # @param entries [ActiveRecord::Relation<AccountEntry>] what was added up
  # @param by [String, nil] the column the total is grouped by: only what is added inside one group matters
  # @return [String, nil]
  def warning(entries, by: nil)
    columns = ["account_entries.name", "COALESCE(account_entries.cumulative, 0) = 1", "account_entries.capital_commitment_id IS NULL", "account_entries.entry_type"]
    # Checked against the table's own columns, as it goes into the query as it is
    columns << "account_entries.#{by}" if AccountEntry.column_names.include?(by.to_s)
    # One narrow read of which kinds are in it: a few rows for each name
    groups = entries.unscope(:order, :includes).distinct.pluck(*columns.map { |column| Arel.sql(column) }).group_by { |values| values[4] }.values.map { |rows| rows.map { |values| Kind.new(*values.first(4)) } }
    mixed = CHECKS.filter_map { |test, words| words if groups.any?(&test) }
    "DO NOT use this total: the same money is in it more than once. It adds #{mixed.join('; and ')}. Ask again." if mixed.any?
  end

  # A formula may store a balance to date as an ordinary entry ("Management Fee and GST to Date")
  def to_date?(kind) = kind.type.to_s.casecmp?("Running Total") || kind.name.to_s.match?(RUNNING_NAME)
end
