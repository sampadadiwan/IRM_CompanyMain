# frozen_string_literal: true

# The table of a list lookup, drawn without waiting to be asked. The model is told to call show_table, and sometimes says
# "the details are on screen" without doing it (owner, 2026-12-20: "Cant see the details"). A show_table that follows
# replaces this one; it chooses better columns, so this only has to be a sensible default.
module JarvisAutoTable
  NAMES = %w[investor investor_name full_name name title portfolio_company].freeze
  CONTEXT = %w[capital_call capital_distribution fund instrument kind import_type].freeze
  STATES = %w[status submission_status_label outcome verified state].freeze
  MAX_COLUMNS = 6

  module_function

  # @return [String, nil] the table's HTML, marked so the panel drops it when another table replaces it; nil for a lookup
  #   that is not a list of records (a total, a count, one record)
  def render(session:, call_ref:, tool:, args:, rows:)
    return unless tool.start_with?("list_") && args["aggregate"].blank? && rows.any?

    table = JarvisAnswerTable.render(session:, call_ref:, columns: columns(rows))
    table && table[:html] && %(<div data-jarvis-auto>#{table[:html]}</div>).html_safe
  end

  # Who or what, which call or fund, the amounts, a date and the state: whatever of these the rows carry
  def columns(rows)
    keys = rows.first.keys
    named = NAMES & keys
    money = keys.select { |key| rows.any? { |row| JarvisAnswerTable::MONEY.match?(row[key].to_s) } }
    dates = keys.grep(/date/).first(1)
    (named.first(1) + (CONTEXT & keys).first(2) + money.first(3) + dates + (STATES & keys).first(1)).uniq.first(MAX_COLUMNS)
  end
end
