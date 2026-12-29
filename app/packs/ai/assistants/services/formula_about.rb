# frozen_string_literal: true

# One rule of a fund, for "what breaks if I switch it off": what it reads, what reads it, and what happens without it.
class FormulaAbout
  MAX_NAMES = 12

  def initialize(data, name)
    @data = data
    @name = name.to_s.strip
  end

  # @return [Hash] { which_rule: } when no rule has the name; names holds, in small letters, what the findings are looked for by
  def call
    found = book.rules.select { |rule| rule.name.to_s.casecmp?(@name) }
    found = book.rules.select { |rule| book.names_of(rule).any? { |made| made.casecmp?(@name) } } if found.empty?
    return not_found if found.empty?

    { rules: found.first(MAX_NAMES).map { |rule| card(rule) }, rules_with_this_name: (found.size if found.size > 1), names: [@name, *found.map(&:name), *found.flat_map { |rule| book.names_of(rule) }].map(&:downcase).uniq }.compact
  end

  private

  def book = @data.book

  def not_found
    { overall: "#{@data.fund.name} has no rule or entry of this name; say so, and do not describe one", which_rule: close.presence || book.running.map(&:name).uniq.first(MAX_NAMES),
      rules: { in_all: @data.rules_in_all }, remember: FundFormulaChecks::REMEMBER }
  end

  # Rules sharing a word with the name asked for
  def close
    words = @name.downcase.scan(/[[:alnum:]]{4,}/)
    book.rules.map(&:name).uniq.select { |name| words.any? { |word| name.downcase.include?(word) } }.first(MAX_NAMES)
  end

  def card(rule)
    readers = rule.in_ordinary_runs? ? book.readers_of(rule) : []
    { rule: rule.label, switched_on: rule.on?, runs_in: runs_in(rule), makes: book.names_of(rule).first(MAX_NAMES), entry_type: rule.entry_type, works_out: fixed_words(rule) || ExplainFundFormulaTool.in_words(rule.record), reads: names(book.links.fetch(rule.id, []).map { |id| book.by_id[id] }),
      read_by: names(readers), without_it: without(rule, readers), last_changed: @data.date(rule.updated_at), view_link: rule.link }.compact
  end

  # A rule that is only a number gives that number whatever happened in the period: no zero of it is a finding
  def fixed_words(rule)
    text = rule.record.formula.to_s.strip
    "always #{text}: a fixed number typed in the rule, worked out from nothing" if text.match?(/\A-?\d+(?:\.\d+)?\z/)
  end

  def names(rules) = rules.map(&:name).uniq.first(MAX_NAMES).presence

  def runs_in(rule)
    return "only when the financial statements are made" if rule.statements?

    "every run#{", or a run for the tags #{rule.tags.to_sentence}" if rule.tags.any?}"
  end

  # A figure read by name that is not there adds up to nil; one the rule insists on stops the run
  def without(rule, readers)
    return "it is switched off now" unless rule.on?
    return "no other rule reads it; its own entries would not be made for a new period, and those of past periods stay" if readers.empty?

    made = book.names_of(rule).map(&:downcase)
    strict = readers.select { |reader| reader.reads.any? { |read| read.kind == :field && !read.guarded && made.any? { |name| FundFormula.to_varable_name(name) == read.name } } }
    return "the run is likely to stop at #{FormulaFinding.listed(strict.map(&:name))}" if strict.any?

    "the run would not stop: #{FormulaFinding.listed(readers.map(&:name))} would count it as nil, or use the last period's figure, with no warning. #{size_words(rule)}".strip
  end

  def size_words(rule)
    return unless @data.last_period

    # A shared-out cost keeps the day it was typed for, so the whole period is read, not its last day
    period = @data.last_period
    cents = @data.entries(period.dates).not_cumulative.where(fund_formula_id: rule.id, allocation_run_id: period.run_ids).where.not(capital_commitment_id: nil).sum(:amount_cents)
    "It came to #{@data.money(cents)} for all investors in #{@data.period_words(period.dates)}." if cents.nonzero?
  end
end
